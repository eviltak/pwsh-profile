function Get-LastPathSeparatorIndex {
    param([string]$Text)
    if (-not $Text) { return -1 }
    [Math]::Max($Text.LastIndexOf('\'), $Text.LastIndexOf('/'))
}

# Returns @{ Inner; Quote }; Quote is '' if unquoted.
function Split-QuotedText {
    param([string]$Text)
    if ($Text.Length -ge 2 -and ($Text[0] -eq "'" -or $Text[0] -eq '"')) {
        $q = [string]$Text[0]
        $inner = $Text.Substring(1)
        if ($inner.EndsWith($q)) {
            $inner = $inner.Substring(0, $inner.Length - 1)
        }
        return @{ Inner = $inner; Quote = $q }
    }
    @{ Inner = $Text; Quote = '' }
}

# True if $Text contains a real expansion site (variable or leading ~ on a
# bareword). Uses the parser so single-quoted strings and backtick-escaped
# '$'/'~' are correctly recognised as literal.
function Test-HasExpansionSite {
    param([string]$Text)
    if (-not $Text) { return $false }
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
    if ($null -ne $ast.Find({ $args[0] -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
        return $true
    }
    $null -ne $ast.Find({
        $n = $args[0]
        $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $n.StringConstantType -eq [System.Management.Automation.Language.StringConstantType]::BareWord -and
        $n.Value -match '^~[/\\]'
    }, $true)
}

# Transforms a single CompletionResult:
#   Command:                    strip trailing '.exe' (skip if user typed it).
#   ProviderItem / Container:   replace completion's parent dir with typed parent
#                               dir, preserving '~', '$var', '$env:VAR' prefixes.
# Other ResultTypes pass through.
function Convert-CompletionMatch {
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.CompletionResult]$Match,

        [AllowEmptyString()]
        [string]$TypedText = ''
    )

    $resultType = $Match.ResultType
    $completionText = $Match.CompletionText
    $listItemText = $Match.ListItemText
    $toolTip = $Match.ToolTip

    $compParts = Split-QuotedText $completionText
    $compInner = $compParts.Inner
    $compQuote = $compParts.Quote

    $typedInner = (Split-QuotedText $TypedText).Inner

    switch ($resultType) {
        ([System.Management.Automation.CompletionResultType]::Command) {
            if ($compInner.EndsWith('.exe', [System.StringComparison]::OrdinalIgnoreCase)) {
                $stripped = $compInner.Substring(0, $compInner.Length - 4)
                # Skip strip if typed text isn't a prefix of the stripped form;
                # PSReadLine's LCP-insertion would otherwise delete typed chars.
                if ($stripped.StartsWith($typedInner, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $compInner = $stripped
                    if ($listItemText.EndsWith('.exe', [System.StringComparison]::OrdinalIgnoreCase)) {
                        $listItemText = $listItemText.Substring(0, $listItemText.Length - 4)
                    }
                }
            }
        }
        { $_ -eq [System.Management.Automation.CompletionResultType]::ProviderItem -or $_ -eq [System.Management.Automation.CompletionResultType]::ProviderContainer } {
            $typedSep = Get-LastPathSeparatorIndex $typedInner
            $compSep = Get-LastPathSeparatorIndex $compInner
            # Only rewrite when the typed text actually has an expansion site;
            # otherwise we'd collapse multi-segment completions like
            # git-completion's 'foo\ba' -> 'foo\bar\baz\file.txt'.
            if ($typedSep -ge 0 -and $compSep -ge 0 -and $compSep -lt ($compInner.Length - 1) -and
                (Test-HasExpansionSite $TypedText)) {
                $typedDir = $typedInner.Substring(0, $typedSep + 1)
                $leaf = $compInner.Substring($compSep + 1)
                $compInner = $typedDir + $leaf
            }
        }
    }

    $newText = if ($compQuote) { "$compQuote$compInner$compQuote" } else { $compInner }
    [System.Management.Automation.CompletionResult]::new($newText, $listItemText, $resultType, $toolTip)
}

# Maps Convert-CompletionMatch over a CommandCompletion, preserving
# ReplacementIndex/Length so PSReadLine replaces the same span.
function Edit-CompletionResult {
    [OutputType([System.Management.Automation.CommandCompletion])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.CommandCompletion]$Completion,

        [AllowEmptyString()]
        [string]$TypedText = ''
    )

    if ($Completion.CompletionMatches.Count -eq 0) {
        return $Completion
    }

    $newMatches = [System.Collections.ObjectModel.Collection[System.Management.Automation.CompletionResult]]::new()
    foreach ($m in $Completion.CompletionMatches) {
        $newMatches.Add((Convert-CompletionMatch -Match $m -TypedText $TypedText))
    }

    [System.Management.Automation.CommandCompletion]::new(
        $newMatches,
        $Completion.CurrentMatchIndex,
        $Completion.ReplacementIndex,
        $Completion.ReplacementLength
    )
}

# Installs a global TabExpansion2 wrapper. Idempotent.
function Install-CompletionTweaks {
    [CmdletBinding()]
    param()

    if (-not (Get-Variable -Name __OriginalTabExpansion2 -Scope Global -ErrorAction SilentlyContinue)) {
        $global:__OriginalTabExpansion2 = $function:TabExpansion2
    }

    function global:TabExpansion2 {
        [CmdletBinding(DefaultParameterSetName = 'ScriptInputSet')]
        Param(
            [Parameter(ParameterSetName = 'ScriptInputSet', Mandatory = $true, Position = 0)]
            [AllowEmptyString()]
            [string] $inputScript,
            [Parameter(ParameterSetName = 'ScriptInputSet', Position = 1)]
            [int] $cursorColumn = $inputScript.Length,
            [Parameter(ParameterSetName = 'AstInputSet', Mandatory = $true, Position = 0)]
            [System.Management.Automation.Language.Ast] $ast,
            [Parameter(ParameterSetName = 'AstInputSet', Mandatory = $true, Position = 1)]
            [System.Management.Automation.Language.Token[]] $tokens,
            [Parameter(ParameterSetName = 'AstInputSet', Mandatory = $true, Position = 2)]
            [System.Management.Automation.Language.IScriptPosition] $positionOfCursor,
            [Parameter(ParameterSetName = 'ScriptInputSet', Position = 2)]
            [Parameter(ParameterSetName = 'AstInputSet', Position = 3)]
            [Hashtable] $options = $null
        )

        $result = & $global:__OriginalTabExpansion2 @PSBoundParameters
        if ($null -eq $result) { return $result }

        $typedText = ''
        if ($result.ReplacementLength -gt 0) {
            if ($PSCmdlet.ParameterSetName -eq 'ScriptInputSet') {
                if ($result.ReplacementIndex -ge 0 -and ($result.ReplacementIndex + $result.ReplacementLength) -le $inputScript.Length) {
                    $typedText = $inputScript.Substring($result.ReplacementIndex, $result.ReplacementLength)
                }
            } else {
                $fullScript = $ast.Extent.Text
                if ($result.ReplacementIndex -ge 0 -and ($result.ReplacementIndex + $result.ReplacementLength) -le $fullScript.Length) {
                    $typedText = $fullScript.Substring($result.ReplacementIndex, $result.ReplacementLength)
                }
            }
        }

        Edit-CompletionResult -Completion $result -TypedText $typedText
    }
}

function Uninstall-CompletionTweaks {
    [CmdletBinding()]
    param()

    if (Get-Variable -Name __OriginalTabExpansion2 -Scope Global -ErrorAction SilentlyContinue) {
        Set-Item -Path function:global:TabExpansion2 -Value $global:__OriginalTabExpansion2
        Remove-Variable -Name __OriginalTabExpansion2 -Scope Global
    }
}

Export-ModuleMember -Function Install-CompletionTweaks, Uninstall-CompletionTweaks, Edit-CompletionResult
