#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-INSTALL-NOVICE-1: the module is ready for the PowerShell Gallery (design
# section 13). Test-ModuleManifest accepts the manifest; it has the fields the
# Gallery shows; and FunctionsToExport names every function of Public/ and
# nothing else, so the Gallery lists exactly the module's cmdlets. Nothing
# here publishes: publishing needs the owner's key (SF-GALLERY-PUBLISH-1).
#
# SF-MODULE-PACKAGE-1: tools/Build-SfModulePackage.ps1 makes the folder of the
# package, and the installed module works from that folder alone. The tests
# copy the package to Modules/SoftwareFactory/<version> and run it in a
# process of its own, so the module of the clone cannot answer. The files the
# package adds are changed in that copy: a reader that took the clone's file
# gives a text with no such mark.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:manifestPath = Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1'
    Import-Module $script:manifestPath -Force
    Block-SfExternalCalls

    $script:manifest = Import-PowerShellDataFile -LiteralPath $script:manifestPath
    # The functions of Public/, from the parser: top-level definitions only.
    $script:publicNames = @(foreach ($file in Get-ChildItem -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Public') -Filter '*.ps1' -File) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object Name
        }) | Sort-Object

    $script:tool = Join-Path $script:repoRoot 'tools/Build-SfModulePackage.ps1'
    function Invoke-SfPackageTool {
        <# Runs the tool in a process of its own, as its user does. #>
        param([string]$OutputFolder)
        $out = @(& pwsh -NoProfile -NonInteractive -File $script:tool -OutputFolder $OutputFolder 2>&1 | ForEach-Object { [string]$_ })
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = ($out -join "`n") }
    }
    function Get-SfRelFiles {
        param([string]$Folder)
        @(Get-ChildItem -LiteralPath $Folder -Recurse -File -Force | ForEach-Object { [System.IO.Path]::GetRelativePath($Folder, $_.FullName) -replace '\\', '/' } | Sort-Object)
    }
    $script:buildOut = Join-Path $TestDrive 'out'
    $script:build = Invoke-SfPackageTool $script:buildOut
    $script:package = Join-Path $script:buildOut 'SoftwareFactory'
    $script:mark = InModuleScope SoftwareFactory { Get-SfPackageMarkName }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the module manifest' {

    It 'Test-ModuleManifest accepts it' {
        $errs = $null
        $m = Test-ModuleManifest -Path $script:manifestPath -ErrorAction SilentlyContinue -ErrorVariable errs
        $errs | Should -BeNullOrEmpty
        $m.Name | Should -Be 'SoftwareFactory'
    }

    It 'found the Public functions to compare' {
        $script:publicNames.Count | Should -BeGreaterThan 5
    }

    It 'FunctionsToExport names every Public function, and nothing else' {
        $listed = @($script:manifest.FunctionsToExport)
        $listed | Should -Not -Contain '*'
        @($listed | Sort-Object) | Should -Be $script:publicNames
    }

    It 'the loaded module exports every Public function' {
        @((Get-Module SoftwareFactory).ExportedFunctions.Keys | Sort-Object) | Should -Be $script:publicNames
    }

    It 'has the fields the PowerShell Gallery shows' {
        $script:manifest.Description | Should -Not -BeNullOrEmpty
        $script:manifest.Author | Should -Be 'Software Factory'
        $script:manifest.ModuleVersion | Should -Match '^\d+\.\d+\.\d+$'
        @($script:manifest.PrivateData.PSData.Tags).Count | Should -BeGreaterThan 2
        foreach ($tag in $script:manifest.PrivateData.PSData.Tags) { $tag | Should -Not -Match '\s' -Because 'a Gallery tag has no space' }
        $script:manifest.PrivateData.PSData.ProjectUri | Should -Match '^https://example\.com/'
    }

    # SF-SHARING-FILES-1: the owner chose the MIT licence on 2026-12-10. Before,
    # this test said that the manifest names no licence.
    It 'names the MIT licence, and the copyright line of the LICENSE file' {
        $script:manifest.PrivateData.PSData.LicenseUri | Should -BeExactly 'https://choosealicense.com/licenses/mit/'
        $line = @(Get-Content -LiteralPath (Join-Path $script:repoRoot 'LICENSE') | Where-Object { $_ -match '^Copyright\b' })
        $line.Count | Should -Be 1
        $script:manifest.Copyright | Should -BeExactly "$($line[0])."
    }
}

Describe 'the package folder' {

    BeforeAll {
        $script:added = @(
            $script:mark
            'LICENSE'
            'docs/agent-guide.md'
            'src/app/demo/demo-snapshot.js'
            'src/app/external/data.js'
            'src/app/index.html'
            Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'schemas') -Filter '*.schema.json' -File | ForEach-Object { "schemas/$($_.Name)" }
        )
    }

    It 'the tool makes the folder, and says the version and the commit' {
        $script:build.ExitCode | Should -Be 0 -Because $script:build.Text
        $script:build.Text | Should -Match ([regex]::Escape($script:manifest.ModuleVersion))
        $head = [string](& git -C $script:repoRoot rev-parse HEAD)
        $script:build.Text | Should -Match $head
    }

    It 'holds every tracked file of the module, the files the module reads, and nothing else' {
        $module = @(& git -C $script:repoRoot ls-files -- src/SoftwareFactory | ForEach-Object { $_.Substring('src/SoftwareFactory/'.Length) })
        $module.Count | Should -BeGreaterThan 60
        $script:added.Count | Should -BeGreaterThan 15
        @(Get-SfRelFiles $script:package) | Should -Be @($module + $script:added | Sort-Object)
    }

    It 'each file has the bytes of the clone''s file' {
        $checked = 0
        foreach ($rel in Get-SfRelFiles $script:package) {
            if ($rel -ceq $script:mark) { continue }
            $from = if ($script:added -ccontains $rel) { Join-Path $script:repoRoot $rel } else { Join-Path $script:repoRoot 'src/SoftwareFactory' $rel }
            (Get-FileHash -LiteralPath (Join-Path $script:package $rel)).Hash | Should -Be (Get-FileHash -LiteralPath $from).Hash -Because $rel
            $checked++
        }
        $checked | Should -BeGreaterThan 60
    }

    It 'holds each file of the fixed list that Start-SfApp serves, and each path the module asks for' {
        $map = InModuleScope SoftwareFactory { Get-SfAppServerFileMap -Demo }
        $map.Count | Should -BeGreaterThan 3
        foreach ($entry in $map.Values) { Join-Path $script:package 'src/app' $entry.File | Should -Exist }
        $have = @(Get-SfRelFiles $script:package)
        $asked = 0
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory') -Recurse -Filter '*.ps1' -File) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($call in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -eq 'Get-SfFactoryFilePath' }, $true)) {
                $call.CommandElements.Count | Should -Be 3 -Because "$($file.Name) calls it with -Path and one word"
                # A word made at run time counts as any one name.
                $pattern = [string]$call.CommandElements[2].Value -replace '\$\([^)]*\)', '*' -replace '\$\w+(\.\w+)?', '*'
                @($have | Where-Object { $_ -clike $pattern }).Count | Should -BeGreaterThan 0 -Because "$($file.Name) reads $pattern"
                $asked++
            }
        }
        $asked | Should -BeGreaterThan 7
    }

    It 'the tool never writes into a folder that is there, or into the clone' {
        $again = Invoke-SfPackageTool $script:buildOut
        $again.ExitCode | Should -Not -Be 0
        $again.Text | Should -Match 'is there already'
        $inside = Join-Path $script:repoRoot 'sf-module-package-1-test'
        $refused = Invoke-SfPackageTool $inside
        try {
            $refused.ExitCode | Should -Not -Be 0
            $refused.Text | Should -Match 'inside the clone'
            Test-Path -LiteralPath $inside | Should -BeFalse
        }
        finally { if (Test-Path -LiteralPath $inside) { Remove-Item -LiteralPath $inside -Recurse -Force } }
    }
}

Describe 'the package folder of a clone with local files' {
    # A small clone, so this test puts no file into the real one.
    BeforeAll {
        $script:small = Join-Path $TestDrive 'small'
        foreach ($rel in @(& git -C $script:repoRoot ls-files -co --exclude-standard -- src/SoftwareFactory src/app schemas docs/agent-guide.md LICENSE tools/Build-SfModulePackage.ps1)) {
            $to = Join-Path $script:small $rel
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($to))
            [System.IO.File]::Copy((Join-Path $script:repoRoot $rel), $to)
        }
        & git -C $script:small init -q
        & git -C $script:small add -A
        & git -C $script:small -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m 'x'
        function Invoke-SfSmallTool {
            param([string]$Name)
            $folder = Join-Path $TestDrive $Name
            $out = @(& pwsh -NoProfile -NonInteractive -File (Join-Path $script:small 'tools/Build-SfModulePackage.ps1') -OutputFolder $folder 2>&1 | ForEach-Object { [string]$_ })
            [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = ($out -join "`n"); Package = (Join-Path $folder 'SoftwareFactory') }
        }
    }

    It 'says that a commit holds each file when that is true' {
        $clean = Invoke-SfSmallTool 'clean'
        $clean.ExitCode | Should -Be 0 -Because $clean.Text
        $clean.Text | Should -Not -Match 'Do not publish'
    }

    It 'leaves out a file that git does not track, and says not to publish' {
        [System.IO.File]::WriteAllText((Join-Path $script:small 'src/SoftwareFactory/Private/local.txt'), 'local')
        [System.IO.File]::WriteAllText((Join-Path $script:small 'schemas/local.schema.json'), '{}')
        [System.IO.File]::WriteAllText((Join-Path $script:small 'src/app/snapshot.json'), '{}')
        try {
            $run = Invoke-SfSmallTool 'local'
            $run.ExitCode | Should -Be 0 -Because $run.Text
            Join-Path $run.Package 'Private/local.txt' | Should -Not -Exist
            Join-Path $run.Package 'schemas/local.schema.json' | Should -Not -Exist
            Join-Path $run.Package 'src/app/snapshot.json' | Should -Not -Exist
            $run.Text | Should -Match 'Do not publish'
        }
        finally { foreach ($rel in 'src/SoftwareFactory/Private/local.txt', 'schemas/local.schema.json', 'src/app/snapshot.json') { [System.IO.File]::Delete((Join-Path $script:small $rel)) } }
    }

    It 'says not to publish when <_> has a change that no commit holds' -ForEach @(
        'LICENSE', 'docs/agent-guide.md', 'schemas/work-types.schema.json', 'src/app/index.html', 'src/SoftwareFactory/SoftwareFactory.psm1'
    ) {
        [System.IO.File]::AppendAllText((Join-Path $script:small $_), "`n")
        try { (Invoke-SfSmallTool "changed-$([System.IO.Path]::GetFileName($_))").Text | Should -Match 'Do not publish' }
        finally { [System.IO.File]::Copy((Join-Path $script:repoRoot $_), (Join-Path $script:small $_), $true) }
    }

    It 'stops when git does not track a file of the list' {
        & git -C $script:small rm -q --cached docs/agent-guide.md
        try {
            $run = Invoke-SfSmallTool 'untracked'
            $run.ExitCode | Should -Not -Be 0
            $run.Text | Should -Match 'docs/agent-guide\.md'
            $run.Text | Should -Match 'does not track'
            $run.Package | Should -Not -Exist
        }
        finally { & git -C $script:small add docs/agent-guide.md }
    }

    It 'stops when the module folder holds a second copy of a file of the list' {
        $second = Join-Path $script:small 'src/SoftwareFactory/docs/agent-guide.md'
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($second))
        [System.IO.File]::WriteAllText($second, 'second')
        & git -C $script:small add src/SoftwareFactory/docs/agent-guide.md
        try {
            $run = Invoke-SfSmallTool 'second'
            $run.ExitCode | Should -Not -Be 0
            $run.Text | Should -Match 'one copy of each file'
            $run.Package | Should -Not -Exist
        }
        finally { & git -C $script:small rm -q -f src/SoftwareFactory/docs/agent-guide.md }
    }

    It 'stops, and leaves no package folder, when a file of the list is missing' {
        [System.IO.File]::Delete((Join-Path $script:small 'docs/agent-guide.md'))
        try {
            $run = Invoke-SfSmallTool 'missing'
            $run.ExitCode | Should -Not -Be 0
            $run.Text | Should -Match 'docs/agent-guide\.md'
            $run.Package | Should -Not -Exist
        }
        finally { [System.IO.File]::Copy((Join-Path $script:repoRoot 'docs/agent-guide.md'), (Join-Path $script:small 'docs/agent-guide.md'), $true) }
    }
}

Describe 'the installed package, in a process of its own' {

    BeforeAll {
        $script:build.ExitCode | Should -Be 0 -Because $script:build.Text
        # The layout of an install: a folder with the version (Install-PSResource,
        # design section 15), in a folder of PSModulePath.
        $script:modules = Join-Path $TestDrive 'Modules'
        $script:installed = Join-Path $script:modules 'SoftwareFactory' $script:manifest.ModuleVersion
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:modules 'SoftwareFactory'))
        Copy-Item -LiteralPath $script:package -Destination $script:installed -Recurse

        # The files the package adds say that they are the installed ones.
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:installed 'schemas') -Filter '*.json' -File) {
            $json = [System.IO.File]::ReadAllText($file.FullName)
            [System.IO.File]::WriteAllText($file.FullName, '{ "x-installed": "installed copy",' + $json.Substring($json.IndexOf('{') + 1))
        }
        foreach ($rel in 'src/app/index.html', 'docs/agent-guide.md') { [System.IO.File]::AppendAllText((Join-Path $script:installed $rel), "`n<!-- installed copy -->`n") }

        # An unrelated repository that holds the folder of the modules, with
        # files at the paths of the factory: before SF-MODULE-PACKAGE-1 the
        # factory source read these as the module.
        foreach ($rel in 'src/SoftwareFactory/unrelated.ps1', 'schemas/unrelated.json') {
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName((Join-Path $script:modules $rel)))
            [System.IO.File]::WriteAllText((Join-Path $script:modules $rel), 'unrelated')
        }
        & git -C $script:modules init -q
        & git -C $script:modules add -- src schemas
        & git -C $script:modules -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m 'unrelated'
        & git -C $script:modules update-ref refs/remotes/origin/main HEAD

        [System.IO.File]::Copy((Join-Path $PSScriptRoot '_ExternalGuard.ps1'), (Join-Path $TestDrive 'guard.ps1'))
        $script:childFile = Join-Path $TestDrive 'child.ps1'
        [System.IO.File]::WriteAllText($script:childFile, @'
param([string]$ResultPath)
$ErrorActionPreference = 'Stop'
Import-Module SoftwareFactory
. (Join-Path $PSScriptRoot 'guard.ps1')
Block-SfExternalCalls
$mod = Get-Module SoftwareFactory
$answer = [ordered]@{ base = $mod.ModuleBase; guid = [string]$mod.Guid }

# The boundary, with fixed answers.
$target = @{
    repository = 'contoso/app'; defaultBranch = 'main'; private = $false; hasCommits = $true; headCommit = ('b' * 40)
    paths = @('README.md'); files = @{ 'README.md' = '# App' }; blobs = @{}; labels = @()
    issues = @(@{ number = 2; title = 'Factory control'; author = 'contoso-owner'; labels = @() })
    openBootstrapPullRequest = $null; bootstrapBranches = @(); ghLogin = 'contoso-owner'
}
& $mod {
    param($t)
    $script:testTarget = $t
    $script:gitCalls = 0
    function script:Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
    function script:Read-SfBootstrapTarget { param($Repository) $script:testTarget }
    function script:Get-SfBranchProtectionState { param($Repository, $Branch) @{ State = 'protected'; Reason = $null } }
    function script:Get-SfCopilotCodingAgentState { param($Repository) 'not-found' }
    function script:Get-SfWorkerAdminState { param($Repository) @{ State = 'not-known'; Reason = 'The test gives no answer.' } }
    function script:Get-SfIssueState { param($Repository, $Number) 'found' }
    function script:Invoke-SfGitHubRest { throw 'The test met a GitHub call.' }
} $target

$plan = Invoke-SfBootstrap -Repository contoso/app -Tools claude -AcceptUnproven routines-coordinator, claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly
$answer.plan = @{ stop = [bool]$plan.Plan.Stop; reasons = @($plan.Plan.StopReasons); files = @($plan.Plan.Files | ForEach-Object path); report = @($plan.Report) }

# The starter set has the GitHub Actions coordinator, which needs the module copy.
$starter = Invoke-SfBootstrap -Repository contoso/app -Tools claude -AcceptUnproven claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly
$answer.starter = @{ stop = [bool]$starter.Plan.Stop; report = @($starter.Report) }

# The readiness check, on a target with the files of the first plan.
foreach ($f in $plan.Plan.Files) { $target['files'][$f.path] = $f.text; $target['paths'] += $f.path }
$answer.ready = @(Test-SfFactoryReady -Repository contoso/app | ForEach-Object { @{ check = $_.Check; result = $_.Result; detail = $_.Detail } })

$answer.schemas = [ordered]@{}
foreach ($name in & $mod { (Get-ChildItem function:Get-Sf*SchemaText).Name }) {
    $documents = if ($name -eq 'Get-SfWorkerScriptSchemaText') { 'input', 'result' } else { @('') }
    foreach ($document in $documents) { $answer.schemas["$name $document".Trim()] = [string](& $mod { param($n, $d) if ($d) { & $n -Document $d } else { & $n } } $name $document) }
}

# Start-SfApp with no port: the loop hands one request to the real handler,
# which runs in a second runspace with the module.
& $mod {
    function script:Open-SfAppListener { param($Port) [pscustomobject]@{ Port = 50123; Listener = $null } }
    function script:Close-SfAppListener { param($Listener) }
    function script:Invoke-SfAppListenerLoop {
        param($Listener, $Until, $TakesBody, $Handler)
        $script:pages = @(foreach ($url in '/', '/external/data.js', '/demo/demo-snapshot.js') {
                $got = & $Handler @{ Method = 'GET'; RawUrl = $url; HostHeader = '127.0.0.1:50123'; Origin = $null; SessionHeader = $null; LaunchHeader = $null; ContentType = $null; Body = $null; BodyTooLarge = $false }
                @{ url = $url; status = $got.Status; text = [System.Text.Encoding]::UTF8.GetString([byte[]]$got.Body) }
            })
    }
}
Start-SfApp -Demo -NoBrowser *> $null
$answer.pages = @(& $mod { $script:pages })

$answer.guide = [System.IO.File]::ReadAllText((Join-Path $mod.ModuleBase 'docs' 'agent-guide.md'))
$answer.guidePath = & $mod { Get-SfFactoryFilePath -Path 'docs/agent-guide.md' }

# The module path that a worker's script gets.
& $mod { function script:Invoke-SfWorkerStartOnEvent { param($Repository, $Issue, $WorkType, $Place, $ScriptEnvironment) $script:scriptEnv = $ScriptEnvironment; throw 'stop here' } }
try { $null = Invoke-SfCopilotAgentStart -Repository contoso/app -Issue 7 -WorkType copilot-coding-agent } catch { $answer.startError = $_.Exception.Message }
$answer.modulePath = & $mod { $script:scriptEnv['SF_MODULE_PATH'] }

# Last: no git call for the factory source.
$answer.source = & $mod { function script:Invoke-SfGitBytes { $script:gitCalls++; throw 'git ran' }; Read-SfFactoryModuleSource }
$answer.gitCalls = & $mod { $script:gitCalls }
[System.IO.File]::WriteAllText($ResultPath, ($answer | ConvertTo-Json -Depth 12))
'@)
        $resultPath = Join-Path $TestDrive 'answer.json'
        $oldPath = $env:PSModulePath
        try {
            $env:PSModulePath = $script:modules
            Push-Location $TestDrive
            $said = @(& pwsh -NoProfile -NonInteractive -File $script:childFile -ResultPath $resultPath 2>&1 | ForEach-Object { [string]$_ })
        }
        finally { Pop-Location; $env:PSModulePath = $oldPath }
        if (-not (Test-Path -LiteralPath $resultPath)) { throw "The installed module did not run: $($said -join "`n")" }
        $script:answer = [System.IO.File]::ReadAllText($resultPath) | ConvertFrom-Json -AsHashtable
    }

    It 'loads by its name from the folder with the version, with the module id' {
        $script:answer['base'] | Should -BeExactly $script:installed
        $script:answer['guid'] | Should -Be ([string]$script:manifest['GUID'])
    }

    It 'Invoke-SfBootstrap -PlanOnly gives a plan' {
        $script:answer['plan']['stop'] | Should -BeFalse -Because ($script:answer['plan']['reasons'] -join ' ')
        $script:answer['plan']['files'] | Should -Contain '.factory/work-types.json'
        $script:answer['plan']['files'] | Should -Contain '.factory/settings.json'
    }

    It 'with the GitHub Actions coordinator, the plan stops and says that a package cannot write the module copy' {
        $script:answer['starter']['stop'] | Should -BeTrue
        $text = $script:answer['starter']['report'] -join "`n"
        $text | Should -Match 'Not known: the bootstrap could not read the factory module\. The module runs from an installed package, not from a clone of the factory\.'
        $text | Should -Match 'Run the bootstrap from a clone of the factory\.'
    }

    It 'the factory source runs no git, also in a folder that another repository holds' {
        $script:answer['source']['State'] | Should -BeExactly 'not-known'
        $script:answer['source']['Reason'] | Should -Match 'installed package'
        @($script:answer['source']['Files']).Count | Should -Be 0
        $script:answer['gitCalls'] | Should -Be 0
    }

    It 'Test-SfFactoryReady reads the settings and the registry' {
        $lines = @($script:answer['ready'])
        $lines.Count | Should -BeGreaterThan 5
        foreach ($check in 'Settings file', 'Work-type registry') { @($lines | Where-Object { $_['check'] -eq $check })[0]['result'] | Should -Be 'Passed' }
    }

    It 'reads each schema from the package' {
        $schemas = $script:answer['schemas']
        # Every schema reader of the module, found by its name in the clone.
        $readers = @(InModuleScope SoftwareFactory { (Get-ChildItem function:Get-Sf*SchemaText).Name })
        $readers.Count | Should -BeGreaterThan 6
        $schemas.Count | Should -Be ($readers.Count + 1) -Because 'the worker script schema is two files'
        foreach ($name in $schemas.Keys) { ($schemas[$name] | ConvertFrom-Json -AsHashtable)['x-installed'] | Should -BeExactly 'installed copy' -Because $name }
    }

    It 'Start-SfApp serves the page of the package' {
        $pages = @($script:answer['pages'])
        $pages.Count | Should -Be 3
        foreach ($page in $pages) { $page['status'] | Should -Be 200 -Because $page['url'] }
        $pages[0]['text'] | Should -Match '<!-- installed copy -->'
    }

    It 'holds the agent guide at docs/agent-guide.md of the module folder' {
        $script:answer['guide'] | Should -Match '^# Agent guide'
        $script:answer['guide'] | Should -Match '<!-- installed copy -->'
        $script:answer['guidePath'] | Should -BeExactly (Join-Path $script:installed 'docs' 'agent-guide.md')
    }

    It 'a worker''s script finds the installed module, by SF_MODULE_PATH and by its name' {
        $script:answer['modulePath'] | Should -BeExactly (Join-Path $script:installed 'SoftwareFactory.psd1') -Because $script:answer['startError']
        $start = Join-Path $script:installed 'Templates/bootstrap/work-types/claude-code-pc-builder/start.ps1'
        $oldPath = $env:PSModulePath
        $oldModule = $env:SF_MODULE_PATH
        try {
            foreach ($way in 'path', 'name') {
                if ($way -eq 'path') { $env:SF_MODULE_PATH = $script:answer['modulePath']; $env:PSModulePath = $TestDrive } else { [Environment]::SetEnvironmentVariable('SF_MODULE_PATH', [NullString]::Value); $env:PSModulePath = $script:modules }
                # Exit code 1: no module. Exit code 2: the module refused the input.
                $null = & pwsh -NoProfile -NonInteractive -File $start -InputPath (Join-Path $TestDrive 'none.json') -ResultPath (Join-Path $TestDrive 'none-result.json') 2>&1
                $LASTEXITCODE | Should -Be 2 -Because "the script finds the module by its $way"
            }
        }
        finally {
            $env:PSModulePath = $oldPath
            [Environment]::SetEnvironmentVariable('SF_MODULE_PATH', $(if ($null -eq $oldModule) { [NullString]::Value } else { $oldModule }))
        }
    }
}

Describe 'the module copy of a target, in a process of its own' {

    It 'reads its schemas from the copy' {
        # What the bootstrap writes: src/SoftwareFactory/ and schemas/ in .factory/module/.
        $copy = Join-Path $TestDrive 'target/.factory/module'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $copy 'src'))
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory') -Destination (Join-Path $copy 'src/SoftwareFactory') -Recurse
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $copy 'schemas'))
        [System.IO.File]::WriteAllText((Join-Path $copy 'schemas/work-types.schema.json'), 'the copy of the target')
        $said = & pwsh -NoProfile -NonInteractive -Command "Import-Module '$copy/src/SoftwareFactory/SoftwareFactory.psd1'; & (Get-Module SoftwareFactory) { Get-SfWorkTypeSchemaText }" 2>&1
        [string]$said | Should -BeExactly 'the copy of the target'
    }
}
