if ($env:SSH_CONNECTION) {
    Clear-Host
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

### Environment variables
$env:EDITOR = "vim"
$env:SHELL = "pwsh"
# Required for zellij to use byte-reader path (raw VT bytes) instead of
# ReadConsoleInput, which strips ESC from OSC replies on Windows.
$env:TERM = "xterm-256color"
$env:COLORTERM = "truecolor"
