@{
    RootModule        = 'SoftwareFactory.psm1'
    ModuleVersion     = '0.1.0'
    Author            = 'Software Factory'
    Description       = 'The Software Factory: the guard, the step table, the work-type registry, the version rule and the per-target settings file.'
    PowerShellVersion = '7.2'
    # Public/ holds one exported cmdlet per file; the .psm1 exports every
    # function defined there by name, so this list stays open.
    FunctionsToExport = '*'
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
