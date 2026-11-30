#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COORDINATOR-GUARD-1 (review findings): the coordinator never makes the
# merge call. Design section 5, How the coordinator asks the guard: only the
# merge command calls Invoke-SfGitHubMergeCall, and no code path of the
# coordinator sends a PUT.
#
# The gate (tests/unit/_NoMergeCallGate.ps1) is an ALLOW-LIST read through
# the PowerShell parser. It starts at the coordinator's files and the merge
# proof writer, follows every module function they call, and reads the
# top-level code of each file it reaches. Anything not on its lists is a
# finding. Each rule has a planted example below, so the gate is shown to
# catch it. It is a static check of the module's source: the coordinator's
# GitHub identity and the guard at the merge command are the real control.
# This file does not load the module: it only parses source files.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_NoMergeCallGate.ps1')
    $script:rootFiles = @(
        'src/SoftwareFactory/Public/Invoke-SfCoordinatorRun.ps1'
        'src/SoftwareFactory/Private/coordinator/CoordinatorRun.ps1'
        'src/SoftwareFactory/Private/coordinator/CoordinatorJob.ps1'
        'src/SoftwareFactory/Private/coordinator/CoordinatorLock.ps1'
        'src/SoftwareFactory/Private/coordinator/CoordinatorHost.ps1'
        'src/SoftwareFactory/Private/external/CoordinatorGitHub.ps1'
        'src/SoftwareFactory/Private/external/MergeProofGitHub.ps1'
    )
    function Get-SfModuleSources {
        $src = Join-Path $script:repoRoot 'src/SoftwareFactory'
        $all = @{}
        foreach ($f in Get-ChildItem -LiteralPath $src -Recurse -File -Include '*.ps1', '*.psm1') {
            $rel = [System.IO.Path]::GetRelativePath($script:repoRoot, $f.FullName).Replace('\', '/')
            $all[$rel] = [System.IO.File]::ReadAllText($f.FullName)
        }
        $all
    }
    # A planted world: one root file, one helper file, and the REST boundary
    # file with the two boundary functions as stubs.
    function Invoke-SfPlanted {
        param([string]$Root, [string]$Helper = 'function Get-SfHelperX { 1 }')
        $boundary = "function Invoke-SfGitHubRest { 1 }`nfunction Invoke-SfGitHubCall { 1 }"
        Get-SfMergeCallGateFindings -Sources @{ 'src/root.ps1' = $Root; 'src/helper.ps1' = $Helper; 'src/SoftwareFactory/Private/external/GitHubRest.ps1' = $boundary } -RootFiles @('src/root.ps1')
    }
    $script:real = Get-SfMergeCallGateFindings -Sources (Get-SfModuleSources) -RootFiles $script:rootFiles
}

Describe 'the coordinator never makes the merge call (an allow-list gate over every function it reaches)' {

    It 'every coordinator file, the merge proof writer and every function they call pass the gate' {
        $sources = Get-SfModuleSources
        foreach ($r in $script:rootFiles) { $sources.ContainsKey($r) | Should -BeTrue -Because "$r must be read" }
        $script:real.Findings | Should -BeNullOrEmpty
        foreach ($fn in 'get-sfnextstep', 'get-sfmergeproofjson', 'read-sfmergeproofanswer', 'invoke-sfgithubrest', 'invoke-sfgithubcall', 'test-sfmergeallowed', 'get-sfguarddecision') {
            $script:real.Reached | Should -Contain $fn
        }
        $script:real.Reached.Count | Should -BeGreaterThan 60
    }

    It 'every entry of each allow-list is used by the code the gate reads: a list holds no spare entry' {
        @($script:SfGateCmdletParams.Keys | Where-Object { -not $script:real.Used.Cmdlets.Contains($_) }) | Should -BeNullOrEmpty
        foreach ($c in $script:SfGateCmdletParams.Keys) {
            foreach ($p in $script:SfGateCmdletParams[$c]) {
                ($script:real.Used.Params.ContainsKey($c) -and $script:real.Used.Params[$c].Contains($p)) | Should -BeTrue -Because "$c takes $p only if the code uses it"
            }
        }
        @($script:SfGateMethods | Where-Object { -not $script:real.Used.Methods.Contains($_) }) | Should -BeNullOrEmpty
        @($script:SfGateStaticCalls | Where-Object { -not $script:real.Used.StaticCalls.Contains($_) }) | Should -BeNullOrEmpty
        @($script:SfGateTypes | Where-Object { -not $script:real.Used.Types.Contains($_) }) | Should -BeNullOrEmpty
        @($script:SfGateDelegateArgs | Where-Object { -not $script:real.Used.DelegateArgs.Contains($_) }) | Should -BeNullOrEmpty
    }

    It 'the cmdlet allow-list holds no alias, Add-Member takes only note properties, and the method list holds no method that runs code' {
        foreach ($c in $script:SfGateCmdletParams.Keys) {
            @(Get-Command -Name $c -CommandType Cmdlet -ErrorAction SilentlyContinue).Count | Should -Be 1 -Because "$c must be a cmdlet, not an alias"
        }
        @($script:SfGateCmdletParams['Add-Member'] | Where-Object { $_ -notin 'NotePropertyName', 'NotePropertyValue', 'InputObject' }) | Should -BeNullOrEmpty
        @($script:SfGateMethods | Where-Object { $script:SfGateRunMethods -contains $_.ToLowerInvariant() }) | Should -BeNullOrEmpty
    }

    It 'reflection finds the delegate overloads: Replace (Regex) is one, and the gate checks the arguments of every one' {
        $names = Get-SfGateDelegateMethods -StaticTypes @($script:SfGateStaticCalls | ForEach-Object { ($_ -split '::')[0] } | Sort-Object -Unique)
        $names.Contains('Replace') | Should -BeTrue
        $names.Contains('ConvertAll') | Should -BeTrue -Because 'List.ConvertAll takes a delegate: the reflection reads the instance types'
        $names.Contains('Substring') | Should -BeFalse
        # With no type to read, the answer is an empty set, never nothing.
        $script:SfGateInstanceTypesSaved = $script:SfGateInstanceTypes
        try { $script:SfGateInstanceTypes = @(); (Get-SfGateDelegateMethods -StaticTypes @()).Count | Should -Be 0 }
        finally { $script:SfGateInstanceTypes = $script:SfGateInstanceTypesSaved }
    }

    It 'System.IO.File: the coordinator reads with ReadAllText and writes only with WriteAllText (the REST boundary''s temporary body file), named in what the gate does not prove' {
        @($script:SfGateStaticCalls | Where-Object { $_ -like 'System.IO.File::*' }) | Should -Be @('System.IO.File::ReadAllText', 'System.IO.File::WriteAllText')
        (Get-Content -Raw -LiteralPath (Join-Path $script:repoRoot 'tests/unit/_NoMergeCallGate.ps1')) | Should -Match 'File\.WriteAllText'
    }

    It 'the same gate finds the merge call of the merge command: it sees the real call' {
        $result = Get-SfMergeCallGateFindings -Sources (Get-SfModuleSources) -RootFiles @('src/SoftwareFactory/Public/Invoke-SfJobMerge.ps1')
        @($result.Findings | Where-Object { $_ -like '*calls the merge function Invoke-SfGitHubMergeCall*' }).Count | Should -BeGreaterThan 0
        @($result.Findings | Where-Object { $_ -like '*a root file defines the merge function Invoke-SfJobMerge*' }).Count | Should -Be 1
    }

    # Re-review 5 of SF-COORDINATOR-GUARD-1: only the two boundary functions,
    # by name, are exempt; every other function of GitHubRest.ps1 is read by
    # every rule.
    It 'a helper in the REST boundary file other than the two boundary functions is read by every rule (<What>)' -ForEach @(
        @{ What = 'a PUT through Invoke-SfGitHubCall'; Body = 'function Update-SfPullRequestX { param($Repository, $PullRequest, $Commit) Invoke-SfGitHubCall -Method ''PUT'' -Path "repos/$Repository/pulls/$PullRequest/merge" -Body ([ordered]@{ sha = $Commit }) }'; Want = '*Update-SfPullRequestX: a call of Invoke-SfGitHubCall whose -Method is not one constant*' }
        @{ What = 'an ampersand call of gh pr merge'; Body = 'function Update-SfPullRequestX { & gh pr merge 1 }'; Want = '*Update-SfPullRequestX: an ampersand call of something that is not a literal script block*' }
        @{ What = 'gh api -X PUT'; Body = 'function Update-SfPullRequestX { gh api -X PUT repos/contoso/app/pulls/1/merge }'; Want = '*Update-SfPullRequestX: calls gh outside the REST boundary*' }
    ) {
        $boundary = "function Invoke-SfGitHubRest { 1 }`nfunction Invoke-SfGitHubCall { 1 }`n$Body"
        $result = Get-SfMergeCallGateFindings -Sources @{ 'src/root.ps1' = 'function Invoke-SfRootX { Update-SfPullRequestX }'; 'src/SoftwareFactory/Private/external/GitHubRest.ps1' = $boundary } -RootFiles @('src/root.ps1')
        @($result.Findings | Where-Object { $_ -like $Want }).Count | Should -BeGreaterThan 0 -Because "it found: $($result.Findings -join ' | ')"
    }

    It 'the real boundary functions keep their exemption: their own gh call and -Method pass-through are not findings' {
        @($script:real.Findings | Where-Object { $_ -like '*GitHubRest.ps1*' }) | Should -BeNullOrEmpty
        $script:real.Reached | Should -Contain 'invoke-sfgithubcall'
    }
    It 'a planted world with only allowed calls has no finding' {
        $root = @'
function Invoke-SfRootX {
    param([int]$Count)
    $done = { param($x) $x }
    $null = & $done 1
    $try = { param([scriptblock]$Read) & $Read }
    $null = & $try { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app' }
    Invoke-SfGitHubRest -Method POST -Path 'repos/contoso/app/issues' -Body @{ title = 'x' }
    Invoke-SfGitHubRest -Method:PATCH -Path 'x'
    $null = @(@{ Value = 1 }) | ForEach-Object Value
    $null = @(1, 2) | Where-Object { $_ -gt 1 } | Sort-Object { $_ } | Select-Object -First $Count
    $null = 'a,b'.Split(',')
    $null = [System.Math]::Max(1, 2)
    Get-SfHelperX
}
'@
        (Invoke-SfPlanted -Root $root).Findings | Should -BeNullOrEmpty
    }

    It 'a planted <What> is a finding' -ForEach @(
        @{ What = 'merge call in a root function'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubMergeCall -Repository x -PullRequest 1 -Commit y }'; Want = '*calls the merge function Invoke-SfGitHubMergeCall*' }
        @{ What = 'merge call two helpers away'; Root = 'function Invoke-SfRootX { Get-SfHelperX }'; Helper = "function Get-SfHelperX { Get-SfHelperY }`nfunction Get-SfHelperY { Invoke-SfGitHubMergeCall -Repository x }"; Want = '*Get-SfHelperY: calls the merge function Invoke-SfGitHubMergeCall*' }
        @{ What = 'merge command'; Root = 'function Invoke-SfRootX { Invoke-SfJobMerge -Repository x -Job 1 -PullRequest 2 }'; Want = '*calls the merge function Invoke-SfJobMerge*' }
        @{ What = 'new module merge function by its name pattern'; Root = 'function Invoke-SfRootX { Start-SfAutoMergeX }'; Helper = 'function Start-SfAutoMergeX { 1 }'; Want = '*calls the merge function Start-SfAutoMergeX*' }
        @{ What = 'PUT method'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubRest -Method PUT -Path x }'; Want = '*-Method is not one constant*' }
        @{ What = 'put method in lower case'; Root = "function Invoke-SfRootX { Invoke-SfGitHubRest -Method 'put' -Path x }"; Want = '*-Method is not one constant*' }
        @{ What = 'method in a variable'; Root = 'function Invoke-SfRootX { $m = ''GET''; Invoke-SfGitHubRest -Method $m -Path x }'; Want = '*-Method is not one constant*($m)*' }
        @{ What = 'method built from parts'; Root = "function Invoke-SfRootX { Invoke-SfGitHubRest -Method ('P' + 'UT') -Path x }"; Want = '*-Method is not one constant*' }
        @{ What = 'method with a colon from a variable'; Root = 'function Invoke-SfRootX { $m = 1; Invoke-SfGitHubCall -Method:$m -Path x }'; Want = '*Invoke-SfGitHubCall whose -Method is not one constant*' }
        @{ What = 'call with no method'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubRest -Path x }'; Want = '*(no -Method)*' }
        @{ What = 'the -Method parameter abbreviated'; Root = "function Invoke-SfRootX { Invoke-SfGitHubCall -Meth ('P' + 'UT') -Path x }"; Want = '*-Method is not one constant*' }
        @{ What = 'splatted call'; Root = 'function Invoke-SfRootX { $a = @{ Method = ''PUT''; Path = ''x'' }; Invoke-SfGitHubRest @a }'; Want = '*a splatted call of Invoke-SfGitHubRest*' }
        @{ What = 'call of a quoted command name'; Root = "function Invoke-SfRootX { & 'Invoke-SfGitHubMergeCall' -Repository x }"; Want = '*ampersand call of something that is not a literal script block*' }
        @{ What = 'command name kept in a variable'; Root = "function Invoke-SfRootX { `$c = 'Invoke-SfGitHubMergeCall'; & `$c -Repository x }"; Want = '*ampersand call*' }
        @{ What = 'script block variable given something else later'; Root = 'function Invoke-SfRootX { $c = { 1 }; $c = $x; & $c }'; Want = '*ampersand call*' }
        @{ What = 'script block parameter of the function itself called'; Root = 'function Invoke-SfRootX { param([scriptblock]$Do) & $Do }'; Want = '*ampersand call*' }
        @{ What = 'name kept as a string'; Root = "function Invoke-SfRootX { `$c = 'Invoke-SfJobMerge' }"; Want = "*the string 'Invoke-SfJobMerge'*" }
        @{ What = 'PUT kept as a string'; Root = "function Invoke-SfRootX { `$verb = 'PUT' }"; Want = "*the string 'PUT'*" }
        @{ What = 'text run as code'; Root = "function Invoke-SfRootX { Invoke-Expression 'x' }"; Want = '*calls Invoke-Expression, which is not*' }
        @{ What = 'web call outside the boundary'; Root = "function Invoke-SfRootX { Invoke-RestMethod -Uri 'https://example.com' -Method Get }"; Want = '*calls Invoke-RestMethod, which is not*' }
        @{ What = 'gh outside the boundary'; Root = 'function Invoke-SfRootX { gh api -X GET repos/x }'; Want = '*calls gh outside the REST boundary*' }
        @{ What = 'script block created from parts and invoked'; Root = "function Invoke-SfRootX { [scriptblock]::Create('Invoke-SfJob' + 'Merge -Repository x').Invoke() }"; Want = '*calls a method that runs code*' }
        @{ What = 'script block created through its full type name'; Root = "function Invoke-SfRootX { `$b = [System.Management.Automation.ScriptBlock]::Create('x') }"; Want = '*runs code (Create*' }
        @{ What = 'Invoke-Command with a created script block'; Root = "function Invoke-SfRootX { Invoke-Command -ScriptBlock ([scriptblock]::Create('Invoke-SfJob' + 'Merge')) }"; Want = '*calls Invoke-Command, which is not*' }
        @{ What = 'InvokeScript of the execution context'; Root = "function Invoke-SfRootX { `$ExecutionContext.InvokeCommand.InvokeScript('Invoke-SfJob' + 'Merge') }"; Want = '*runs code (InvokeScript*' }
        @{ What = 'the found command invoked'; Root = "function Invoke-SfRootX { (Get-Command ('Invoke-SfJob' + 'Merge')).Invoke('x', 1, 2) }"; Want = '*runs code (Invoke*' }
        @{ What = 'the found command invoked through ForEach-Object'; Root = "function Invoke-SfRootX { @(1) | ForEach-Object Invoke }"; Want = '*ForEach-Object with something other than*' }
        @{ What = 'ForEach-Object with a member name from a variable'; Root = 'function Invoke-SfRootX { $m = 1; @(1) | ForEach-Object $m }'; Want = '*ForEach-Object with something other than*' }
        @{ What = 'ForEach-Object -MemberName Invoke'; Root = 'function Invoke-SfRootX { @(1) | ForEach-Object -MemberName Invoke }'; Want = '*ForEach-Object with something other than*' }
        @{ What = 'ForEach-Object with a parameter before the member'; Root = "function Invoke-SfRootX { @(1) | ForEach-Object -ArgumentList 'a9' Invoke }"; Want = '*ForEach-Object with something other than*' }
        @{ What = 'the found command called with the call operator'; Root = "function Invoke-SfRootX { & (Get-Command ('Invoke-SfJob' + 'Merge')) -Repository x }"; Want = '*ampersand call*' }
        @{ What = 'script block from a hashtable called'; Root = 'function Invoke-SfRootX { $h = @{ a = { 1 } }; & $h.a }'; Want = '*ampersand call*' }
        @{ What = 'a file dot-sourced'; Root = 'function Invoke-SfRootX { . ./other.ps1 }'; Want = '*dot call*' }
        @{ What = 'a variable dot-sourced'; Root = 'function Invoke-SfRootX { . $f }'; Want = '*dot call*' }
        @{ What = 'a script path called'; Root = 'function Invoke-SfRootX { & ./other.ps1 }'; Want = '*ampersand call*' }
        @{ What = 'a background job'; Root = 'function Invoke-SfRootX { Start-Job -ScriptBlock { 1 } }'; Want = '*calls Start-Job, which is not*' }
        @{ What = 'a thread job'; Root = 'function Invoke-SfRootX { Start-ThreadJob -ScriptBlock { 1 } }'; Want = '*calls Start-ThreadJob, which is not*' }
        @{ What = 'a script added to a PowerShell object'; Root = "function Invoke-SfRootX { [powershell]::Create().AddScript('x').Invoke() }"; Want = '*runs code (AddScript*' }
        @{ What = 'NewScriptBlock of the execution context'; Root = "function Invoke-SfRootX { `$x = `$ExecutionContext.InvokeCommand.NewScriptBlock('x') }"; Want = '*runs code (NewScriptBlock*' }
        @{ What = 'InvokeCommand read from any object'; Root = 'function Invoke-SfRootX { $ic = $y.InvokeCommand }'; Want = '*reads the member InvokeCommand*' }
        @{ What = 'the execution context read'; Root = 'function Invoke-SfRootX { $s = $ExecutionContext.Host }'; Want = '*uses the automatic variable $ExecutionContext*' }
        @{ What = 'a script added to a PowerShell object it was given'; Root = 'function Invoke-SfRootX { param($ps) $null = $ps.AddScript(''x'') }'; Want = '*runs code (AddScript*' }
        @{ What = 'a method name in a variable'; Root = 'function Invoke-SfRootX { $m = 1; $x.$m() }'; Want = '*a method call whose name is not a constant*' }
        @{ What = 'a member name in a variable'; Root = 'function Invoke-SfRootX { $m = 1; $y = $x.$m }'; Want = '*a member whose name is not a constant*' }
        @{ What = 'file the parser cannot read'; Root = 'function Invoke-SfRootX { if ( }'; Want = '*does not parse*' }
        # Re-review 2 of SF-COORDINATOR-GUARD-1: forms a deny-list let through.
        @{ What = 'script block read from a found command'; Root = "function Invoke-SfRootX { `$sb = (Get-Command ('Invoke-SfJob' + 'Merge')).ScriptBlock }"; Want = '*reads the member ScriptBlock*' }
        @{ What = 'module read from a found command'; Root = 'function Invoke-SfRootX { $m = $c.Module }'; Want = '*reads the member Module*' }
        @{ What = 'session state read from any object'; Root = 'function Invoke-SfRootX { $m = $c.SessionState }'; Want = '*reads the member SessionState*' }
        @{ What = 'execution context read as a member'; Root = 'function Invoke-SfRootX { $m = $c.ExecutionContext }'; Want = '*reads the member ExecutionContext*' }
        @{ What = '.ForEach with a script block from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1).ForEach($sb) }'; Want = '*.ForEach with something other than one literal script block*' }
        @{ What = '.Where with a script block from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1).Where($sb) }'; Want = '*.Where with something other than one literal script block*' }
        @{ What = 'Where-Object with a script block from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Where-Object $sb }'; Want = '*Where-Object with an argument that is not a constant*' }
        @{ What = 'Sort-Object with a script block from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Sort-Object $sb }'; Want = '*Sort-Object with an argument that is not a constant*' }
        @{ What = 'Select-Object with a computed property from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Select-Object @{ e = $sb } }'; Want = '*Select-Object with an argument that is not a constant*' }
        @{ What = 'Group-Object with a script block from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Group-Object -Property $sb }'; Want = '*Group-Object with an argument that is not a constant*' }
        @{ What = 'Sort-Object with a script block from a variable after a colon'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Sort-Object -Property:$sb }'; Want = '*Sort-Object with an argument that is not a constant*' }
        @{ What = 'Measure-Object with a property from a variable'; Root = 'function Invoke-SfRootX { param($sb) @(1) | Measure-Object -Property $sb }'; Want = '*Measure-Object with an argument that is not a constant*' }
        @{ What = 'Measure-Command'; Root = 'function Invoke-SfRootX { Measure-Command { 1 } }'; Want = '*calls Measure-Command, which is not*' }
        @{ What = 'Register-EngineEvent with an action'; Root = 'function Invoke-SfRootX { Register-EngineEvent -SourceIdentifier x -Action { 1 } }'; Want = '*calls Register-EngineEvent, which is not*' }
        @{ What = 'Set-Alias to a built name'; Root = "function Invoke-SfRootX { Set-Alias x ('Invoke-SfJob' + 'Merge') }"; Want = '*calls Set-Alias, which is not*' }
        @{ What = 'sal to a built name'; Root = "function Invoke-SfRootX { sal x ('Invoke-SfJob' + 'Merge') }"; Want = '*calls sal, which is not*' }
        @{ What = 'New-Alias to a built name'; Root = "function Invoke-SfRootX { New-Alias x ('Invoke-SfJob' + 'Merge') }"; Want = '*calls New-Alias, which is not*' }
        @{ What = 'a function copied through the function drive'; Root = 'function Invoke-SfRootX { ${function:Get-SfX} = ${function:Get-SfY} }'; Want = '*uses the function: drive*' }
        @{ What = 'an alias read through the alias drive'; Root = 'function Invoke-SfRootX { $a = ${alias:x} }'; Want = '*uses the alias: drive*' }
        @{ What = 'Set-Item on the function drive'; Root = "function Invoke-SfRootX { Set-Item function:Get-SfX -Value { 1 } }"; Want = '*calls Set-Item, which is not*' }
        @{ What = 'pwsh -Command with a built string'; Root = "function Invoke-SfRootX { pwsh -Command ('Invoke-SfJob' + 'Merge') }"; Want = '*calls pwsh, which is not*' }
        @{ What = 'powershell -Command'; Root = "function Invoke-SfRootX { powershell -Command 'x' }"; Want = '*calls powershell, which is not*' }
        @{ What = 'cmd /c'; Root = "function Invoke-SfRootX { cmd /c 'x' }"; Want = '*calls cmd, which is not*' }
        @{ What = 'a process started through .NET'; Root = "function Invoke-SfRootX { [System.Diagnostics.Process]::Start('pwsh') }"; Want = '*runs code (Start*' }
        @{ What = 'a static call on a type not on the list'; Root = 'function Invoke-SfRootX { [System.Diagnostics.Process]::GetProcesses() }'; Want = '*a static call System.Diagnostics.Process::GetProcesses, which is not on the allow-list*' }
        @{ What = 'a static member of a type not on the list'; Root = 'function Invoke-SfRootX { $x = [System.Environment]::UserName }'; Want = '*a static member of the type System.Environment, which is not on the allow-list*' }
        @{ What = 'a method not on the list'; Root = 'function Invoke-SfRootX { $null = $x.GetEnumerator() }'; Want = '*calls the method GetEnumerator, which is not on the allow-list*' }
        @{ What = 'an alias of an allowed cmdlet'; Root = 'function Invoke-SfRootX { @(1) | % { $_ } }'; Want = '*calls %, which is not*' }
        @{ What = 'a new built-in cmdlet not on the list'; Root = 'function Invoke-SfRootX { Get-Process }'; Want = '*calls Get-Process, which is not a module function or a built-in cmdlet on the allow-list*' }
        # Re-review 3 of SF-COORDINATOR-GUARD-1: argument kinds, not only names.
        @{ What = 'the module read through $MyInvocation'; Root = 'function Invoke-SfRootX { $fns = $MyInvocation.MyCommand | ForEach-Object Module | ForEach-Object ExportedFunctions }'; Want = '*uses the automatic variable $MyInvocation*' }
        @{ What = 'ForEach-Object Module'; Root = 'function Invoke-SfRootX { param($c) $m = $c | ForEach-Object Module }'; Want = '*ForEach-Object with something other than*' }
        @{ What = 'ForEach-Object ExportedFunctions'; Root = 'function Invoke-SfRootX { param($m) $f = $m | ForEach-Object ExportedFunctions }'; Want = '*ForEach-Object with something other than*' }
        @{ What = 'ForEach-Object ScriptBlock'; Root = 'function Invoke-SfRootX { param($fn) $sb = $fn | ForEach-Object ScriptBlock }'; Want = '*ForEach-Object with something other than*' }
        @{ What = 'a ScriptMethod added with Add-Member'; Root = 'function Invoke-SfRootX { param($o, $sb) Add-Member -InputObject $o -MemberType ScriptMethod -Name ToString -Value $sb -Force; $o.ToString(''contoso/app'') }'; Want = '*Add-Member with the parameter -MemberType, which is not on its allow-list*' }
        @{ What = 'a ScriptProperty added with Add-Member'; Root = 'function Invoke-SfRootX { param($o, $sb) Add-Member -InputObject $o -MemberType ScriptProperty -Name X -Value $sb }'; Want = '*Add-Member with the parameter -Value, which is not on its allow-list*' }
        @{ What = 'Regex Replace with a script block as the evaluator'; Root = 'function Invoke-SfRootX { param($sb) [System.Text.RegularExpressions.Regex]::Replace(''a'', ''a'', $sb) }'; Want = '*the method Replace has a delegate overload*' }
        @{ What = '.Replace with a script block'; Root = 'function Invoke-SfRootX { param($re, $sb) $re.Replace(''a'', $sb) }'; Want = '*the method Replace has a delegate overload*' }
        @{ What = 'a foreach variable called'; Root = 'function Invoke-SfRootX { foreach ($b in @({ 1 })) { & $b } }'; Want = '*ampersand call*' }
        @{ What = 'a block variable written again by a foreach'; Root = 'function Invoke-SfRootX { param($xs) $b = { 1 }; foreach ($b in $xs) { }; & $b }'; Want = '*ampersand call*' }
        @{ What = 'a parameter called'; Root = 'function Invoke-SfRootX { param($Name, $b) & $b $Name }'; Want = '*ampersand call*' }
        @{ What = 'a block variable also written through [ref]'; Root = 'function Invoke-SfRootX { $b = { 1 }; Get-SfHelperX ([ref]$b); & $b }'; Want = '*ampersand call*' }
        @{ What = 'a parameter given a block in a branch the call is outside'; Root = 'function Invoke-SfRootX { param($Name, $b) if ($false) { $b = { 1 } }; & $b $Name }'; Want = '*ampersand call*' }
        @{ What = 'a block assigned in a branch the call is outside'; Root = 'function Invoke-SfRootX { if ($x) { $b = { 1 } }; & $b }'; Want = '*ampersand call*' }
        @{ What = 'a block assigned after the call'; Root = 'function Invoke-SfRootX { & $b; $b = { 1 } }'; Want = '*ampersand call*' }
        @{ What = 'a scoped block variable'; Root = 'function Invoke-SfRootX { $script:b = { 1 }; & $script:b }'; Want = '*ampersand call*' }
        @{ What = 'a block variable changed with ++'; Root = 'function Invoke-SfRootX { $b = { 1 }; $b++; & $b }'; Want = '*ampersand call*' }
        @{ What = 'a dot call of a parameter'; Root = 'function Invoke-SfRootX { param($b) . $b }'; Want = '*dot call*' }
        @{ What = 'the $try block called with a block from a variable'; Root = 'function Invoke-SfRootX { param($sb) $try = { param([scriptblock]$Read) & $Read }; $null = & $try $sb }'; Want = '*ampersand call of something that is not a literal script block (& $Read)*' }
        @{ What = '$PSCmdlet'; Root = 'function Invoke-SfRootX { $x = $PSCmdlet.SessionState }'; Want = '*uses the automatic variable $PSCmdlet*' }
        @{ What = '$args used to call'; Root = 'function Invoke-SfRootX { & $args[0] }'; Want = '*uses the automatic variable $args*' }
        @{ What = 'Select-Object -ExpandProperty Module'; Root = 'function Invoke-SfRootX { param($c) $c | Select-Object -ExpandProperty Module }'; Want = '*Select-Object with the parameter -ExpandProperty, which is not on its allow-list*' }
        @{ What = 'a blocked name as a string argument'; Root = 'function Invoke-SfRootX { param($c) $c | Sort-Object ScriptBlock }'; Want = "*the string 'ScriptBlock' names a member that hands back code*" }
        @{ What = 'a positional argument to a cmdlet that takes none'; Root = "function Invoke-SfRootX { Test-Path 'x' }"; Want = '*Test-Path with a positional argument*' }
        @{ What = 'a parameter not on the list'; Root = 'function Invoke-SfRootX { Remove-Item -LiteralPath x -Recurse }'; Want = '*Remove-Item with the parameter -Recurse*' }
        @{ What = 'an abbreviated parameter'; Root = 'function Invoke-SfRootX { Remove-Item -Lit x }'; Want = '*Remove-Item with the parameter -Lit*' }
        @{ What = 'a File write method not on the list'; Root = "function Invoke-SfRootX { [System.IO.File]::AppendAllText('x', 'y') }"; Want = '*a static call System.IO.File::AppendAllText, which is not on the allow-list*' }
        @{ What = 'a parameter given a block at the top level (refused: a parameter is never a block variable)'; Root = 'function Invoke-SfRootX { param($b) $b = { 1 }; & $b }'; Want = '*ampersand call*' }
        @{ What = 'the $try pattern with an untyped parameter'; Root = 'function Invoke-SfRootX { $try = { param($Read) & $Read }; $null = & $try { 1 } }'; Want = '*ampersand call of something that is not a literal script block (& $Read)*' }
        @{ What = '-replace with a script block as the replacement'; Root = 'function Invoke-SfRootX { param($sb) $x = ''a'' -replace ''a'', $sb }'; Want = '*the right side of -replace is not a constant*' }
        @{ What = '-split with a script block as the separator'; Root = 'function Invoke-SfRootX { param($sb) $x = ''a,b'' -split $sb }'; Want = '*the right side of -split is not a constant*' }
        # Re-review 5: one-line rules that close forms real code does not use.
        @{ What = 'a switch clause that is a variable'; Root = 'function Invoke-SfRootX { param($sb, $x) switch ($x) { $sb { 1 } } }'; Want = '*a switch clause that is not a constant or a literal script block*' }
        @{ What = '$Host'; Root = 'function Invoke-SfRootX { $r = $Host.Runspace }'; Want = '*uses the automatic variable $Host*' }
        @{ What = 'a cast to a delegate type'; Root = 'function Invoke-SfRootX { param($sb) $d = [System.Func[object]]$sb }'; Want = '*a cast to a delegate or script block type*' }
        @{ What = 'a cast to a script block'; Root = 'function Invoke-SfRootX { param($t) $b = [scriptblock]$t }'; Want = '*a cast to a delegate or script block type*' }
        @{ What = 'a function drive path as a string'; Root = 'function Invoke-SfRootX { Remove-Item -LiteralPath ''function:Get-SfX'' -Force }'; Want = '*names the function: drive*' }
        @{ What = 'an alias drive path as a string'; Root = 'function Invoke-SfRootX { $p = ''alias:x'' }'; Want = '*names the alias: drive*' }
        @{ What = 'merge command in the top-level code of a file it reads'; Root = "Invoke-SfJobMerge -Repository x -Job 1 -PullRequest 2`nfunction Invoke-SfRootX { 1 }"; Want = '*top-level code: calls the merge function Invoke-SfJobMerge*' }
    ) {
        $h = if ($Helper) { $Helper } else { 'function Get-SfHelperX { 1 }' }
        $result = Invoke-SfPlanted -Root $Root -Helper $h
        @($result.Findings | Where-Object { $_ -like $Want }).Count | Should -BeGreaterThan 0 -Because "the gate must catch a $What; it found: $($result.Findings -join ' | ')"
    }

    It 'a merge call in a function the walk does not reach is not a finding: the walk follows calls' {
        $result = Invoke-SfPlanted -Root 'function Invoke-SfRootX { 1 }' -Helper 'function Get-SfHelperX { Invoke-SfGitHubMergeCall -Repository x }'
        $result.Findings | Should -BeNullOrEmpty
        $result.Reached | Should -Be @('invoke-sfrootx')
    }

    It 'a comment that names the merge call is not code' {
        (Invoke-SfPlanted -Root "function Invoke-SfRootX {`n    # Invoke-SfGitHubMergeCall -Method PUT`n    1`n}").Findings | Should -BeNullOrEmpty
    }

    It 'root files that define no function are a finding: a gate that reads nothing does not pass' {
        (Get-SfMergeCallGateFindings -Sources @{ 'src/a.ps1' = '1' } -RootFiles @('src/a.ps1')).Findings | Should -Contain 'the root files define no function, so the gate read nothing'
    }
}
