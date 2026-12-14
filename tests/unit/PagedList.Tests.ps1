#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-CI-READ-WORDS-1: one rule for a GitHub list whose pages are objects
# that hold the items in one field (workflow_runs, jobs). Each page must have
# that field as a list, and the count of items must be the total_count GitHub
# gave. Anything else is a failed read (CLAUDE.md hard rule 13).
#
# Before this item, the app snapshot's reader took a page with no field as a
# page with no items, so a jobs page with no jobs field showed as "no CI result
# job yet". The merge proof's reader threw. Now both readers ask one pure
# function (ConvertFrom-SfPagedList), and this file holds both to one fixture
# (tests/fixtures/paged-list/pages.json; AGENTS.md section 1, item 7).
#
# Both readers run with their real parse path: only Invoke-SfGitHubCall, the
# one call that runs gh, is a stand-in. It gives the slurped pages as text, as
# gh api --paginate --slurp does.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $fixtureFile = Join-Path $script:repoRoot 'tests/fixtures/paged-list/pages.json'
    $script:fixture = [System.IO.File]::ReadAllText($fixtureFile) | ConvertFrom-Json -AsHashtable
    $script:pagesText = $null
    $script:callCount = 0
    $script:ranCases = 0
    Mock -ModuleName SoftwareFactory Invoke-SfGitHubCall {
        $script:callCount++
        if ($script:callCount -gt 5) { throw 'The stand-in for gh was called more than 5 times.' }
        [pscustomobject]@{ Ok = $true; Status = 200; Headers = @{}; Text = $script:pagesText; Said = ''; Calls = 1 }
    }

    function Set-SfTestPages {
        param($Pages)
        $script:callCount = 0
        $script:pagesText = ConvertTo-Json -InputObject @($Pages) -Depth 20 -Compress
    }
    # The merge proof's reader: a failed read throws.
    function Invoke-SfTestProofList {
        param([string]$Field)
        InModuleScope SoftwareFactory -Parameters @{ f = $Field } {
            param($f)
            try { [pscustomobject]@{ Ok = $true; Items = (Get-SfMergeProofList -Path 'repos/contoso/target/actions/runs/5/jobs' -Query @{ per_page = 100 } -ItemField $f); Reason = $null } }
            catch { [pscustomobject]@{ Ok = $false; Items = $null; Reason = $_.Exception.Message } }
        }
    }
    # The app snapshot's reader: a failed read is Ok false with a reason.
    function Invoke-SfTestAppList {
        param([string]$Field)
        InModuleScope SoftwareFactory -Parameters @{ f = $Field } {
            param($f)
            $answer = Invoke-SfAppSnapshotRead -Path 'repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100' -Paginate -PageField $f
            [pscustomobject]@{ Ok = $answer.Ok; Items = $answer.Data; Reason = $answer.Reason }
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the fixture of the paged list rule' {

    It 'has cases that pass and cases that fail, each with a field and pages' {
        $cases = @($script:fixture.cases)
        $cases.Count | Should -BeGreaterOrEqual 15
        @($cases | Where-Object { $_.ok }).Count | Should -BeGreaterOrEqual 3
        @($cases | Where-Object { -not $_.ok }).Count | Should -BeGreaterOrEqual 10
        foreach ($case in $cases) {
            $case.field | Should -BeIn @('jobs', 'workflow_runs') -Because $case.name
            $case.Contains('pages') | Should -BeTrue -Because $case.name
            if ($case.ok) { $case.count | Should -BeOfType [long] -Because $case.name }
        }
    }
}

Describe 'one rule, two readers: <name>' -ForEach @(
    ([System.IO.File]::ReadAllText((Join-Path ([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))) 'tests/fixtures/paged-list/pages.json')) | ConvertFrom-Json -AsHashtable).cases
) {

    BeforeEach { Set-SfTestPages $pages; $script:ranCases++ }

    It 'the pure rule gives the fixture''s answer' {
        $r = InModuleScope SoftwareFactory -Parameters @{ pg = $pages; f = $field } {
            param($pg, $f)
            ConvertFrom-SfPagedList -Pages $pg -ItemField $f -ReadName 'GET repos/contoso/target/actions/runs/5/jobs'
        }
        $r.Ok | Should -Be $ok
        if ($ok) { @($r.Items).Count | Should -Be $count; $r.Reason | Should -BeNullOrEmpty }
        else { $r.Items | Should -BeNullOrEmpty; $r.Reason | Should -BeLike 'GitHub gave *GET repos/contoso/target/actions/runs/5/jobs.' }
    }

    It 'the merge proof''s reader gives the fixture''s answer' {
        $r = Invoke-SfTestProofList -Field $field
        $script:callCount | Should -Be 1
        $r.Ok | Should -Be $ok -Because "$($r.Reason)"
        if ($ok) { @($r.Items).Count | Should -Be $count }
        else { $r.Reason | Should -BeLike 'GitHub gave *GET repos/contoso/target/actions/runs/5/jobs.' }
    }

    It 'the app snapshot''s reader gives the fixture''s answer' {
        $r = Invoke-SfTestAppList -Field $field
        $script:callCount | Should -Be 1
        $r.Ok | Should -Be $ok -Because "$($r.Reason)"
        if ($ok) { @($r.Items).Count | Should -Be $count }
        else {
            $r.Items | Should -BeNullOrEmpty
            $r.Reason | Should -BeLike 'GitHub gave *GET repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100.'
        }
    }
}

Describe 'every case of the fixture ran' {

    It 'ran 3 tests for each case (a -ForEach that binds nothing runs 0)' {
        $script:ranCases | Should -Be (3 * @($script:fixture.cases).Count)
    }
}

Describe 'the reasons of a failed paged read' {

    It 'names the field that a page does not have' {
        $r = InModuleScope SoftwareFactory { ConvertFrom-SfPagedList -Pages @(@{ total_count = 0 }) -ItemField 'jobs' -ReadName 'GET x' }
        $r.Reason | Should -BeExactly 'GitHub gave a page with no jobs for GET x.'
    }

    It 'says that no page came' {
        $r = InModuleScope SoftwareFactory { ConvertFrom-SfPagedList -Pages @() -ItemField 'jobs' -ReadName 'GET x' }
        $r.Reason | Should -BeExactly 'GitHub gave no page for GET x.'
    }

    It 'gives the count and the total of a read cut short' {
        $r = InModuleScope SoftwareFactory { ConvertFrom-SfPagedList -Pages @(@{ total_count = 3; jobs = @(@{ id = 1 }) }) -ItemField 'jobs' -ReadName 'GET x' }
        $r.Reason | Should -BeExactly 'GitHub gave 1 of 3 items for GET x.'
    }

    It 'gives the items in the order of the pages' {
        $r = InModuleScope SoftwareFactory { ConvertFrom-SfPagedList -Pages @(@{ total_count = 3; jobs = @(@{ id = 1 }, @{ id = 2 }) }, @{ total_count = 3; jobs = @(@{ id = 3 }) }) -ItemField 'jobs' -ReadName 'GET x' }
        @($r.Items | ForEach-Object { $_['id'] }) | Should -Be @(1, 2, 3)
    }
}
