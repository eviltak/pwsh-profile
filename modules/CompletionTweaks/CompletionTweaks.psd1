@{
    RootModule        = 'CompletionTweaks.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = '755e119a-912d-4f99-9db1-5e012845975f'
    Author            = 'Arav Singhal'
    Description       = 'Tab completion tweaks: strip .exe from PATH command completions and preserve typed path prefixes (~, $var, $env:VAR) instead of letting the engine expand them.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Install-CompletionTweaks', 'Uninstall-CompletionTweaks', 'Edit-CompletionResult')
    CmdletsToExport   = @()
    AliasesToExport   = @()
    VariablesToExport = @()
}
