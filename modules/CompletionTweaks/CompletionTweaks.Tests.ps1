BeforeAll {
    $modulePath = Join-Path $PSScriptRoot 'CompletionTweaks.psd1'
    Import-Module $modulePath -Force

    function New-Match {
        param(
            [string]$CompletionText,
            [string]$ListItemText = $CompletionText,
            [System.Management.Automation.CompletionResultType]$ResultType = [System.Management.Automation.CompletionResultType]::Text,
            [string]$ToolTip = $CompletionText
        )
        [System.Management.Automation.CompletionResult]::new($CompletionText, $ListItemText, $ResultType, $ToolTip)
    }

    function New-Completion {
        param(
            [System.Management.Automation.CompletionResult[]]$Matches,
            [int]$ReplacementIndex = 0,
            [int]$ReplacementLength = 0,
            [int]$CurrentMatchIndex = -1
        )
        $coll = [System.Collections.ObjectModel.Collection[System.Management.Automation.CompletionResult]]::new()
        foreach ($m in $Matches) { $coll.Add($m) }
        [System.Management.Automation.CommandCompletion]::new($coll, $CurrentMatchIndex, $ReplacementIndex, $ReplacementLength)
    }
}

AfterAll {
    Remove-Module CompletionTweaks -ErrorAction SilentlyContinue
}

Describe 'Edit-CompletionResult: .exe stripping' {
    It 'strips .exe from a Command match when typed text is a prefix of the stripped form' {
        $c = New-Completion -Matches @(New-Match -CompletionText 'rg.exe' -ResultType Command) -ReplacementLength 2
        $r = Edit-CompletionResult -Completion $c -TypedText 'rg'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'rg'
        $r.CompletionMatches[0].ListItemText | Should -BeExactly 'rg'
    }

    It 'preserves .exe when user explicitly typed the full extension' {
        $c = New-Completion -Matches @(New-Match -CompletionText 'rg.exe' -ResultType Command) -ReplacementLength 6
        $r = Edit-CompletionResult -Completion $c -TypedText 'rg.exe'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'rg.exe'
    }

    It 'preserves .exe when stripping would shorten past what the user typed' {
        # Typed 'rg.e' is not a prefix of 'rg', so stripping would corrupt the buffer.
        $c = New-Completion -Matches @(New-Match -CompletionText 'rg.exe' -ResultType Command) -ReplacementLength 4
        $r = Edit-CompletionResult -Completion $c -TypedText 'rg.e'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'rg.exe'
    }

    It 'strips .EXE case-insensitively' {
        $c = New-Completion -Matches @(New-Match -CompletionText 'notepad.EXE' -ResultType Command) -ReplacementLength 7
        $r = Edit-CompletionResult -Completion $c -TypedText 'notepad'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'notepad'
    }

    It 'leaves non-.exe extensions alone' {
        $c = New-Completion -Matches @(New-Match -CompletionText 'foo.cmd' -ResultType Command)
        $r = Edit-CompletionResult -Completion $c -TypedText 'foo'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'foo.cmd'
    }

    It 'does not strip .exe from ProviderItem matches (relative-path invocations)' {
        $c = New-Completion -Matches @(New-Match -CompletionText '.\apply.ps1' -ResultType ProviderItem) -ReplacementLength 8
        $r = Edit-CompletionResult -Completion $c -TypedText '.\apply.'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '.\apply.ps1'
    }

    It 'does not strip .exe from ProviderItem matches (absolute-path invocations)' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Windows\System32\notepad.exe' -ResultType ProviderItem) `
            -ReplacementLength 25
        $r = Edit-CompletionResult -Completion $c -TypedText 'C:\Windows\System32\notep'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'C:\Windows\System32\notepad.exe'
    }
}

Describe 'Edit-CompletionResult: path prefix preservation' {
    It 'rewrites the parent of a ProviderContainer to preserve ~' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer) `
            -ReplacementLength 7
        $r = Edit-CompletionResult -Completion $c -TypedText '~\pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '~\pwsh-profile'
    }

    It 'preserves $env:USERPROFILE' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText '$env:USERPROFILE\pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$env:USERPROFILE\pwsh-profile'
    }

    It 'preserves $HOME' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText '$HOME\pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$HOME\pwsh-profile'
    }

    It 'preserves arbitrary user variables' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\projects\myapp\src\main.ps1' -ResultType ProviderItem)
        $r = Edit-CompletionResult -Completion $c -TypedText '$myproj\src\m'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$myproj\src\main.ps1'
    }

    It 'preserves the forward-slash separator the user typed' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText '~/pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '~/pwsh-profile'
    }

    It 'is a no-op for literal absolute paths' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText 'C:\Users\foo\pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'C:\Users\foo\pwsh-profile'
    }

    It 'is a no-op when typed text has no path separator' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'C:\Users\foo\pwsh-profile' -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText 'pwsh-'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'C:\Users\foo\pwsh-profile'
    }

    It 'preserves outer quotes that the engine added around a space-containing path' {
        # User types '~\My D' unquoted; engine expands ~ and auto-quotes the
        # completion because the result contains a space.
        $c = New-Completion `
            -Matches @(New-Match -CompletionText "'C:\Users\foo\My Documents'" -ResultType ProviderContainer)
        $r = Edit-CompletionResult -Completion $c -TypedText '~\My D'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly "'~\My Documents'"
    }

    It 'leaves non-path completion types untouched (Variable)' {
        $c = New-Completion -Matches @(New-Match -CompletionText '$myvar' -ResultType Variable)
        $r = Edit-CompletionResult -Completion $c -TypedText '$my'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$myvar'
    }

    It 'preserves multi-segment completions when typed text has no expansion site (git-completion bug)' {
        # git-completion can collapse single-child paths, returning a completion
        # several segments deeper than the typed prefix. Splitting on the last
        # separator would discard the intermediate segments.
        $c = New-Completion `
            -Matches @(New-Match -CompletionText 'foo\bar\baz\file.txt' -ResultType ProviderItem)
        $r = Edit-CompletionResult -Completion $c -TypedText 'foo\ba'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly 'foo\bar\baz\file.txt'
    }

    It 'treats single-quoted $ as literal (no rewrite)' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText '$lit\bar\baz\file.txt' -ResultType ProviderItem)
        $r = Edit-CompletionResult -Completion $c -TypedText "'`$lit\ba'"
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$lit\bar\baz\file.txt'
    }

    It 'treats single-quoted ~ as literal (no rewrite)' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText '~\bar\baz\file.txt' -ResultType ProviderItem)
        $r = Edit-CompletionResult -Completion $c -TypedText "'~\ba'"
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '~\bar\baz\file.txt'
    }

    It 'treats backtick-escaped $ as literal (no rewrite)' {
        $c = New-Completion `
            -Matches @(New-Match -CompletionText '$lit\bar\baz\file.txt' -ResultType ProviderItem)
        $r = Edit-CompletionResult -Completion $c -TypedText '`$lit\ba'
        $r.CompletionMatches[0].CompletionText | Should -BeExactly '$lit\bar\baz\file.txt'
    }
}

Describe 'Edit-CompletionResult: structural preservation' {
    It 'preserves ReplacementIndex, ReplacementLength, and CurrentMatchIndex' {
        $matches = @(
            New-Match -CompletionText 'rg.exe' -ResultType Command
            New-Match -CompletionText 'rgnupdt.exe' -ResultType Command
        )
        $c = New-Completion -Matches $matches -ReplacementIndex 3 -ReplacementLength 2 -CurrentMatchIndex 1
        $r = Edit-CompletionResult -Completion $c -TypedText 'rg'
        $r.ReplacementIndex | Should -Be 3
        $r.ReplacementLength | Should -Be 2
        $r.CurrentMatchIndex | Should -Be 1
        $r.CompletionMatches.Count | Should -Be 2
    }

    It 'returns the input unchanged when there are no matches' {
        $c = New-Completion -Matches @() -ReplacementIndex 5 -ReplacementLength 3
        $r = Edit-CompletionResult -Completion $c -TypedText 'foo'
        $r.ReplacementIndex | Should -Be 5
        $r.ReplacementLength | Should -Be 3
        $r.CompletionMatches.Count | Should -Be 0
    }
}

Describe 'Install-CompletionTweaks / Uninstall-CompletionTweaks' {
    BeforeEach {
        if (Get-Variable -Name __OriginalTabExpansion2 -Scope Global -ErrorAction SilentlyContinue) {
            Uninstall-CompletionTweaks
        }
    }

    AfterAll {
        if (Get-Variable -Name __OriginalTabExpansion2 -Scope Global -ErrorAction SilentlyContinue) {
            Uninstall-CompletionTweaks
        }
    }

    It 'saves the original TabExpansion2 on install' {
        $original = $function:TabExpansion2
        Install-CompletionTweaks
        $global:__OriginalTabExpansion2 | Should -Not -BeNullOrEmpty
        $global:__OriginalTabExpansion2.ToString() | Should -BeExactly $original.ToString()
    }

    It 'replaces TabExpansion2 with a wrapper on install' {
        $original = $function:TabExpansion2
        Install-CompletionTweaks
        $function:TabExpansion2.ToString() | Should -Not -BeExactly $original.ToString()
    }

    It 'is idempotent: re-running install does not change the saved original' {
        Install-CompletionTweaks
        $savedOriginal = $global:__OriginalTabExpansion2
        Install-CompletionTweaks
        $global:__OriginalTabExpansion2 | Should -Be $savedOriginal
    }

    It 'restores the original TabExpansion2 on uninstall' {
        $original = $function:TabExpansion2
        Install-CompletionTweaks
        Uninstall-CompletionTweaks
        $function:TabExpansion2.ToString() | Should -BeExactly $original.ToString()
    }

    It 'clears the saved original on uninstall' {
        Install-CompletionTweaks
        Uninstall-CompletionTweaks
        (Get-Variable -Name __OriginalTabExpansion2 -Scope Global -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
    }
}

Describe 'TabExpansion2 wrapper: end-to-end' {
    BeforeAll { Install-CompletionTweaks }
    AfterAll { Uninstall-CompletionTweaks }

    It 'strips .exe from a real PATH command completion (rg)' {
        $r = TabExpansion2 'rg' 2
        $hasRg = $r.CompletionMatches | Where-Object {
            $_.ResultType -eq [System.Management.Automation.CompletionResultType]::Command -and $_.CompletionText -eq 'rg'
        }
        $hasRg | Should -Not -BeNullOrEmpty
        $hasExe = $r.CompletionMatches | Where-Object {
            $_.ResultType -eq [System.Management.Automation.CompletionResultType]::Command -and $_.CompletionText -like '*.exe'
        }
        $hasExe | Should -BeNullOrEmpty
    }

    It 'preserves ~ in a real path completion' {
        $homeName = Split-Path -Leaf $HOME
        $childDir = Get-ChildItem -Directory -Path $HOME -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $childDir) { Set-ItResult -Skipped -Because 'no subdirectory under $HOME to complete'; return }
        $prefix = $childDir.Name.Substring(0, [Math]::Min(3, $childDir.Name.Length))
        $input = "~\$prefix"
        $r = TabExpansion2 $input $input.Length
        $r.CompletionMatches.Count | Should -BeGreaterThan 0
        foreach ($m in $r.CompletionMatches) {
            $m.CompletionText | Should -Match '^~\\'
            $m.CompletionText | Should -Not -Match [regex]::Escape($HOME)
        }
    }

    It 'preserves $HOME in a real path completion' {
        $childDir = Get-ChildItem -Directory -Path $HOME -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $childDir) { Set-ItResult -Skipped -Because 'no subdirectory under $HOME to complete'; return }
        $prefix = $childDir.Name.Substring(0, [Math]::Min(3, $childDir.Name.Length))
        $input = "`$HOME\$prefix"
        $r = TabExpansion2 $input $input.Length
        $r.CompletionMatches.Count | Should -BeGreaterThan 0
        foreach ($m in $r.CompletionMatches) {
            $m.CompletionText | Should -Match '^\$HOME\\'
        }
    }

    It 'preserves $env:USERPROFILE in a real path completion' {
        $childDir = Get-ChildItem -Directory -Path $env:USERPROFILE -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $childDir) { Set-ItResult -Skipped -Because 'no subdirectory under USERPROFILE to complete'; return }
        $prefix = $childDir.Name.Substring(0, [Math]::Min(3, $childDir.Name.Length))
        $input = "`$env:USERPROFILE\$prefix"
        $r = TabExpansion2 $input $input.Length
        $r.CompletionMatches.Count | Should -BeGreaterThan 0
        foreach ($m in $r.CompletionMatches) {
            $m.CompletionText | Should -Match '^\$env:USERPROFILE\\'
        }
    }

    It 'leaves a literal absolute path unchanged' {
        $childDir = Get-ChildItem -Directory -Path $HOME -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $childDir) { Set-ItResult -Skipped -Because 'no subdirectory under $HOME to complete'; return }
        $prefix = $childDir.Name.Substring(0, [Math]::Min(3, $childDir.Name.Length))
        $input = "$HOME\$prefix"
        $r = TabExpansion2 $input $input.Length
        $r.CompletionMatches.Count | Should -BeGreaterThan 0
        foreach ($m in $r.CompletionMatches) {
            $m.CompletionText | Should -BeLike "$HOME\*"
        }
    }
}

Describe 'Internal helpers' -Tag 'Internal' {
    It 'Get-LastPathSeparatorIndex returns last index of either separator' {
        InModuleScope CompletionTweaks {
            Get-LastPathSeparatorIndex 'foo\bar/baz' | Should -Be 7
            Get-LastPathSeparatorIndex 'foo/bar\baz' | Should -Be 7
            Get-LastPathSeparatorIndex 'noseps'      | Should -Be -1
            Get-LastPathSeparatorIndex ''            | Should -Be -1
        }
    }

    It 'Split-QuotedText peels matching outer quotes' {
        InModuleScope CompletionTweaks {
            (Split-QuotedText "'foo'").Inner | Should -BeExactly 'foo'
            (Split-QuotedText "'foo'").Quote | Should -BeExactly "'"
            (Split-QuotedText '"foo"').Inner | Should -BeExactly 'foo'
            (Split-QuotedText '"foo"').Quote | Should -BeExactly '"'
            (Split-QuotedText 'foo').Inner   | Should -BeExactly 'foo'
            (Split-QuotedText 'foo').Quote   | Should -BeExactly ''
        }
    }

    It 'Test-HasExpansionSite distinguishes literal vs expanded forms' {
        InModuleScope CompletionTweaks {
            Test-HasExpansionSite '$env:USERPROFILE\foo' | Should -BeTrue
            Test-HasExpansionSite '$HOME\foo'            | Should -BeTrue
            Test-HasExpansionSite '~\foo'                | Should -BeTrue
            Test-HasExpansionSite '~/foo'                | Should -BeTrue
            Test-HasExpansionSite "'`$HOME\foo'"         | Should -BeFalse
            Test-HasExpansionSite "'~\foo'"              | Should -BeFalse
            Test-HasExpansionSite '`$HOME\foo'           | Should -BeFalse
            Test-HasExpansionSite 'foo\bar'              | Should -BeFalse
            Test-HasExpansionSite 'C:\Users\foo'         | Should -BeFalse
            Test-HasExpansionSite ''                     | Should -BeFalse
        }
    }
}
