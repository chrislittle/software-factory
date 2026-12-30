@{
    RootModule        = 'SoftwareFactory.psm1'
    ModuleVersion     = '0.1.0'
    # The module's own id, a random value that never changes. It names no
    # person, tenant or App. tests/unit/NoLiveIdentifiers.Tests.ps1 allows this
    # one id in this one file (SF-MODULE-PACKAGE-1).
    GUID              = '11361541-c575-43e4-a35b-6fc7d1cd7fbd'
    # The project's name, never a person (CLAUDE.md hard rule 11).
    Author            = 'Software Factory'
    CompanyName       = 'Software Factory'
    Copyright         = 'Copyright (c) 2026 the Software Factory contributors.'
    Description       = 'The Software Factory works the backlog of one GitHub repository with AI workers. It holds the bootstrap that puts the factory into a repository, the check of what a repository still needs, the guard, the step table, the work-type registry and the owner''s merge command.'
    PowerShellVersion = '7.2'
    CompatiblePSEditions = @('Core')
    # Every function of Public/, by name (SF-INSTALL-NOVICE-1). The PowerShell
    # Gallery lists the commands from this list. tests/unit/ModulePackage.Tests.ps1
    # fails when a Public/ function is not here, or a name here is not in
    # Public/: a new cmdlet adds its name here.
    FunctionsToExport = @(
        'Get-SfCoordinatorSettingsProblem'
        'Get-SfWorkerJobText'
        'Initialize-SfDeciderAnswer'
        'Invoke-SfBootstrap'
        'Invoke-SfCloudWorkerStart'
        'Invoke-SfCoordinatorRun'
        'Invoke-SfCopilotAgentScript'
        'Invoke-SfCopilotAgentStart'
        'Invoke-SfJobMerge'
        'Invoke-SfPcWorkerRun'
        'Invoke-SfPcWorkerScript'
        'Invoke-SfTestRecordRun'
        'Open-SfJobPullRequest'
        'Publish-SfDeciderAnswer'
        'Publish-SfReviewRecord'
        'Publish-SfTestRecord'
        'Read-SfDeciderAnswer'
        'Read-SfTargetSettings'
        'Start-SfApp'
        'Test-SfCopilotStartSender'
        'Test-SfDeciderJobStart'
        'Test-SfFactoryReady'
        'Test-SfMergeAllowed'
        'Test-SfMergeJobStart'
        'Test-SfRiskyPath'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{
        PSData = @{
            Tags       = @('GitHub', 'automation', 'CI', 'backlog', 'PSEdition_Core')
            # A placeholder until the owner chooses where the project is
            # public (design section 12).
            ProjectUri = 'https://example.com/software-factory'
            # The MIT licence (SF-SHARING-FILES-1). The page of the licence,
            # because the address of the LICENSE file names a real account.
            LicenseUri = 'https://choosealicense.com/licenses/mit/'
        }
    }
}