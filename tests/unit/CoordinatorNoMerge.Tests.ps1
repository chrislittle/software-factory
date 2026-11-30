#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COORDINATOR-GUARD-1 (review finding): the coordinator never makes the
# merge call. Design section 5, How the coordinator asks the guard: only the
# merge command calls Invoke-SfGitHubMergeCall, and no code path of the
# coordinator sends a PUT.
#
# The gate (tests/unit/_NoMergeCallGate.ps1) reads the code through the
# PowerShell parser, starts at the coordinator's files and the merge proof
# writer, and follows every function they call into. It fails closed: a
# method or a command name it cannot read as a constant is a finding.
# Each rule has a planted example below, so the gate is shown to catch it.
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
    # A planted world: one root file and one helper file, with the text given.
    function Invoke-SfPlanted {
        param([string]$Root, [string]$Helper = 'function Get-SfHelperX { 1 }')
        Get-SfMergeCallGateFindings -Sources @{ 'src/root.ps1' = $Root; 'src/helper.ps1' = $Helper } -RootFiles @('src/root.ps1')
    }
}

Describe 'the coordinator never makes the merge call (an AST gate over every function it reaches)' {

    It 'the coordinator, the merge proof writer and every function they call make no merge call and send no PUT' {
        $sources = Get-SfModuleSources
        foreach ($r in $script:rootFiles) { $sources.ContainsKey($r) | Should -BeTrue -Because "$r must be read" }
        $result = Get-SfMergeCallGateFindings -Sources $sources -RootFiles $script:rootFiles
        $result.Findings | Should -BeNullOrEmpty
        # The walk reached past the root files: the step table, the writer,
        # the REST boundary and the guard.
        foreach ($fn in 'get-sfnextstep', 'get-sfmergeproofjson', 'read-sfmergeproofanswer', 'invoke-sfgithubrest', 'invoke-sfgithubcall', 'test-sfmergeallowed', 'get-sfguarddecision') {
            $result.Reached | Should -Contain $fn
        }
        $result.Reached.Count | Should -BeGreaterThan 60
    }

    It 'the same gate finds the merge call of the merge command: it sees the real call' {
        $result = Get-SfMergeCallGateFindings -Sources (Get-SfModuleSources) -RootFiles @('src/SoftwareFactory/Public/Invoke-SfJobMerge.ps1')
        @($result.Findings | Where-Object { $_ -like '*calls Invoke-SfGitHubMergeCall*' }).Count | Should -BeGreaterThan 0
    }

    It 'a planted world with only allowed calls has no finding' {
        $root = @'
function Invoke-SfRootX {
    $done = { param($x) $x }
    $null = & $done 1
    $try = { param([scriptblock]$Read) & $Read }
    $null = & $try { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app' }
    Invoke-SfGitHubRest -Method POST -Path 'repos/contoso/app/issues' -Body @{ title = 'x' }
    Invoke-SfGitHubRest -Method:PATCH -Path 'x'
    Get-SfHelperX
}
'@
        (Invoke-SfPlanted -Root $root).Findings | Should -BeNullOrEmpty
    }

    It 'a planted <What> is a finding' -ForEach @(
        @{ What = 'merge call in a root function'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubMergeCall -Repository x -PullRequest 1 -Commit y }'; Want = '*calls Invoke-SfGitHubMergeCall*' }
        @{ What = 'merge call two helpers away'; Root = 'function Invoke-SfRootX { Get-SfHelperX }'; Helper = "function Get-SfHelperX { Get-SfHelperY }`nfunction Get-SfHelperY { Invoke-SfGitHubMergeCall -Repository x }"; Want = '*Get-SfHelperY: calls Invoke-SfGitHubMergeCall*' }
        @{ What = 'merge command'; Root = 'function Invoke-SfRootX { Invoke-SfJobMerge -Repository x -Job 1 -PullRequest 2 }'; Want = '*calls Invoke-SfJobMerge*' }
        @{ What = 'PUT method'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubRest -Method PUT -Path x }'; Want = '*-Method is not one constant*' }
        @{ What = 'put method in lower case'; Root = "function Invoke-SfRootX { Invoke-SfGitHubRest -Method 'put' -Path x }"; Want = '*-Method is not one constant*' }
        @{ What = 'method in a variable'; Root = 'function Invoke-SfRootX { $m = ''GET''; Invoke-SfGitHubRest -Method $m -Path x }'; Want = '*-Method is not one constant*($m)*' }
        @{ What = 'method built from parts'; Root = "function Invoke-SfRootX { Invoke-SfGitHubRest -Method ('P' + 'UT') -Path x }"; Want = '*-Method is not one constant*' }
        @{ What = 'method with a colon from a variable'; Root = 'function Invoke-SfRootX { $m = 1; Invoke-SfGitHubCall -Method:$m -Path x }'; Want = '*Invoke-SfGitHubCall whose -Method is not one constant*' }
        @{ What = 'call with no method'; Root = 'function Invoke-SfRootX { Invoke-SfGitHubRest -Path x }'; Want = '*(no -Method)*' }
        @{ What = 'splatted call'; Root = 'function Invoke-SfRootX { $a = @{ Method = ''PUT''; Path = ''x'' }; Invoke-SfGitHubRest @a }'; Want = '*a splatted call of Invoke-SfGitHubRest*' }
        @{ What = 'call of a quoted command name'; Root = "function Invoke-SfRootX { & 'Invoke-SfGitHubMergeCall' -Repository x }"; Want = '*calls Invoke-SfGitHubMergeCall*' }
        @{ What = 'command name kept in a variable'; Root = "function Invoke-SfRootX { `$c = 'Invoke-SfGitHubMergeCall'; & `$c -Repository x }"; Want = '*not a constant*' }
        @{ What = 'script block variable given something else later'; Root = 'function Invoke-SfRootX { $c = { 1 }; $c = $x; & $c }'; Want = '*not a constant*' }
        @{ What = 'name kept as a string'; Root = "function Invoke-SfRootX { `$c = 'Invoke-SfJobMerge' }"; Want = "*the string 'Invoke-SfJobMerge'*" }
        @{ What = 'PUT kept as a string'; Root = "function Invoke-SfRootX { `$verb = 'PUT' }"; Want = "*the string 'PUT'*" }
        @{ What = 'text run as code'; Root = "function Invoke-SfRootX { Invoke-Expression 'x' }"; Want = '*calls Invoke-Expression*' }
        @{ What = 'web call outside the boundary'; Root = "function Invoke-SfRootX { Invoke-RestMethod -Uri 'https://example.com' -Method Get }"; Want = '*calls Invoke-RestMethod*' }
        @{ What = 'gh outside the boundary'; Root = 'function Invoke-SfRootX { gh api -X GET repos/x }'; Want = '*calls gh outside the REST boundary*' }
        @{ What = 'file the parser cannot read'; Root = 'function Invoke-SfRootX { if ( }'; Want = '*does not parse*' }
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
