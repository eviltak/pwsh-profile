### Environment variables
$env:EDITOR = "vim"
$env:SHELL = "pwsh"
# Required for zellij to use byte-reader path (raw VT bytes) instead of
# ReadConsoleInput, which strips ESC from OSC replies on Windows.
$env:TERM = "xterm-256color"
$env:COLORTERM = "truecolor"

# Copilot CLI only draws its boxed prompt frame for an allowlist of terminals,
# and WT_SESSION is the sole thing that identifies Windows Terminal. It is
# absent inside zellij panes and over SSH, so force the frame on when it's
# missing. Harmless when WT_SESSION is set, since the frame is already on.
if (-not $env:WT_SESSION) {
    $env:COPILOT_PROMPT_FRAME = "1"
}

# OpenSSH 10.4 omits the user PATH (PowerShell/Win32-OpenSSH#2474).
# Repair command sessions too, before skipping interactive setup.
if ($IsWindows -and $env:SSH_CONNECTION) {
    $sshPathEntries = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in ($env:Path -split ';')) {
        [void]$sshPathEntries.Add($entry.TrimEnd('\'))
    }
    foreach ($entry in ([Environment]::GetEnvironmentVariable('Path', 'User') -split ';')) {
        $entry = [Environment]::ExpandEnvironmentVariables($entry)
        if ($entry -and $sshPathEntries.Add($entry.TrimEnd('\'))) {
            $env:Path = if ($env:Path) { "$env:Path;$entry" } else { $entry }
        }
    }
}

# Skip interactive setup when stdout is redirected (non-interactive pwsh,
# e.g., when sshd invokes `pwsh -c "<subsystem-or-command>"`). Prevents
# profile output from corrupting SFTP/SCP binary protocol and from leaking
# into `ssh host 'cmd'` output.
# See: https://github.com/PowerShell/Win32-OpenSSH/issues/2402
if ([Console]::IsOutputRedirected) { return }

if ($env:SSH_CONNECTION) {
    Clear-Host
    # supports-hyperlinks (used by Copilot CLI etc.) disables OSC 8 on
    # Windows unless WT_SESSION is set, which doesn't propagate over SSH.
    $env:FORCE_HYPERLINK = "1"
}

oh-my-posh init pwsh --config "$PSScriptRoot/theme.omp.yaml" | Invoke-Expression

Import-Module PSReadLine
Set-PSReadLineOption -PredictionSource HistoryAndPlugin
Set-PSReadLineOption -PredictionViewStyle ListView
Set-PSReadLineKeyHandler -Chord 'UpArrow' -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Chord 'DownArrow' -Function HistorySearchForward
Set-PSReadLineKeyHandler -Chord Tab -Function MenuComplete

Import-Module git-completion

Import-Module "$PSScriptRoot/modules/CompletionTweaks" -Force
Install-CompletionTweaks
