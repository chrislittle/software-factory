#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REVIEW-READS-ALL-1: tools/Test-SfReviewReport.ps1, which checks the tables
# of a review report of this repository against the diff. It runs here on a
# small git repository. tests/unit/ReviewTable.Tests.ps1 holds the rules.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:fence = '`' * 3

    function New-SfTestTables {
        <# A report with the rows of the two tables. $null leaves a table out. #>
        param([AllowNull()][string[]]$Files, [AllowNull()][string[]]$Claims = @('none'), [string]$Verdict = 'SHIP')
        $lines = @("Verdict: $Verdict", 'Gaming: solves the problem', '')
        if ($null -ne $Files) { $lines += @("$($script:fence)files-read") + $Files + @($script:fence) }
        if ($null -ne $Claims) { $lines += @("$($script:fence)claims") + $Claims + @($script:fence) }
        $lines -join "`n"
    }
}
AfterAll { Unblock-SfExternalCalls }

Describe 'the check of a report of this repository (tools/Test-SfReviewReport.ps1)' {
    BeforeAll {
        $script:tool = Join-Path $script:repoRoot 'tools/Test-SfReviewReport.ps1'
        $script:repo = Join-Path $TestDrive 'repo'
        $null = New-Item -ItemType Directory -Path $script:repo
        function Invoke-SfTestGit { param([string[]]$Do) $out = & git -C $script:repo -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false -c core.autocrlf=false @Do 2>&1; if ($LASTEXITCODE) { throw "git $Do : $out" } }
        function Set-SfTestFile { param([string]$Name, [string]$Text) [System.IO.File]::WriteAllText((Join-Path $script:repo $Name), $Text) }
        $script:accent = 'caf' + [char]0xE9 + '.md'
        Invoke-SfTestGit @('init', '--quiet', '-b', 'main')
        Set-SfTestFile 'gone.txt' "a`nb`n"
        Set-SfTestFile 'old name.md' ("one line`n" * 20)
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'first')
        Invoke-SfTestGit @('checkout', '--quiet', '-b', 'work')
        Remove-Item -LiteralPath (Join-Path $script:repo 'gone.txt')
        Move-Item -LiteralPath (Join-Path $script:repo 'old name.md') -Destination (Join-Path $script:repo 'new name.md')
        Set-SfTestFile $script:accent "text`n"
        [System.IO.File]::WriteAllBytes((Join-Path $script:repo 'picture.png'), [byte[]](0, 1, 2, 0))
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'second')
        Set-SfTestFile 'later.md' "text`n"
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'third')
        $script:all = @("full $($script:accent)", 'deleted gone.txt', 'full new name.md', 'binary picture.png', 'full later.md')
        function Invoke-SfTestTool {
            param([string]$Report, [string]$Range = 'main...work', [hashtable]$With = @{})
            $file = Join-Path $TestDrive 'review.md'
            [System.IO.File]::WriteAllText($file, $Report)
            $global:LASTEXITCODE = 0
            if ($With.Recheck -and -not $With.Main) { $With.Main = 'main' }
            $out = @(& $script:tool -ReportPath $file -Range $Range -Root $script:repo @With)
            # The tool loads the module again.
            Block-SfExternalCalls
            [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
        }
    }
    AfterAll { Remove-Item -LiteralPath $script:repo -Recurse -Force }

    It 'a complete report: a deleted, a renamed and a binary file, a space and a letter outside ASCII' {
        $r = Invoke-SfTestTool (New-SfTestTables -Files $script:all)
        $r.Out | Should -Be @('Report: complete', 'Changed files: 5. The tables say what the reviewer read. They do not prove it.')
        $r.Code | Should -Be 0
    }

    It 'a report that leaves out a file: refused with its name, and exit code 1' {
        $r = Invoke-SfTestTool (New-SfTestTables -Files @($script:all | Where-Object { $_ -ne 'full later.md' }))
        $r.Out[0..2] | Should -Be @('Report: refused', 'The tables of what the reviewer read are not correct.', '| No row for this file: later.md')
        $r.Code | Should -Be 1
    }

    It 'counts the lines of a text file, and none of a binary file' {
        (Invoke-SfTestTool (New-SfTestTables -Files @($script:all | ForEach-Object { $_ -replace '^full later', 'binary later' }))).Out[2] | Should -BeExactly '| GitHub counts changed lines in this file, so it is not binary: later.md'
    }

    It 'a review needs its claims, a security pass does not, and a re-check names the files of its own range only' {
        $noClaims = New-SfTestTables -Files $script:all -Claims $null -Verdict 'CLEAN'
        (Invoke-SfTestTool $noClaims).Out[2] | Should -BeExactly '| The report has no claims table.'
        (Invoke-SfTestTool $noClaims -With @{ Kind = 'securityReviewer' }).Out[0] | Should -BeExactly 'Report: complete'
        $again = "ok`n$($script:fence)files-read`nfull later.md`n$($script:fence)"
        (Invoke-SfTestTool $again -Range 'work~1..work' -With @{ Recheck = $true }).Out[0] | Should -BeExactly 'Report: complete'
        (Invoke-SfTestTool $again.Replace('full', 'part') -Range 'work~1..work' -With @{ Recheck = $true }).Out[0] | Should -BeExactly 'Report: refused'
    }

    It 'a re-check after a merge of main asks for the files of the branch, and not for the files that main brought' {
        Invoke-SfTestGit @('checkout', '--quiet', '-b', 'side', 'main')
        Set-SfTestFile 'from main.md' "a line of main`n"
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'main moved')
        Invoke-SfTestGit @('checkout', '--quiet', '-b', 'merged', 'work')
        Invoke-SfTestGit @('merge', '--quiet', '--no-edit', 'side')
        $table = { "ok`n$($script:fence)files-read`n$($args -join "`n")`n$($script:fence)" }
        # The merge alone: no file is left to read.
        (Invoke-SfTestTool (& $table) -Range 'work..merged' -With @{ Recheck = $true; Main = 'side' }).Out[0] | Should -BeExactly 'Report: complete'
        # Then the branch changes one file, and takes back one of its own.
        Set-SfTestFile 'fix.md' "another line`n"
        Remove-Item -LiteralPath (Join-Path $script:repo 'later.md')
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'fix')
        $with = @{ Recheck = $true; Main = 'side' }
        (Invoke-SfTestTool (& $table 'full fix.md' 'deleted later.md') -Range 'work..merged' -With $with).Out[0] | Should -BeExactly 'Report: complete'
        # A row for a file of main is allowed.
        (Invoke-SfTestTool (& $table 'full fix.md' 'deleted later.md' 'full from main.md') -Range 'work..merged' -With $with).Out[0] | Should -BeExactly 'Report: complete'
        (Invoke-SfTestTool (& $table 'full from main.md') -Range 'work..merged' -With $with).Out[2..3] | Should -Be @('| No row for this file: fix.md', '| No row for this file: later.md')
        # The branch takes back a file, and main brings one with the same text: git calls it a rename.
        Invoke-SfTestGit @('checkout', '--quiet', '-b', 'pair', 'side')
        Set-SfTestFile 'pair.md' "text`n"
        Invoke-SfTestGit @('add', '-A'); Invoke-SfTestGit @('commit', '--quiet', '-m', 'pair')
        Invoke-SfTestGit @('checkout', '--quiet', 'merged'); Invoke-SfTestGit @('merge', '--quiet', '--no-edit', 'pair')
        (Invoke-SfTestTool (& $table 'full fix.md') -Range 'work..merged' -With @{ Recheck = $true; Main = 'pair' }).Out[2] | Should -BeExactly '| No row for this file: pair.md'
        # With no such branch the tool says so, and never complete.
        { Invoke-SfTestTool (& $table 'full fix.md') -Range 'work..merged' -With @{ Recheck = $true; Main = 'none' } } | Should -Throw 'git could not list the changed files of none...work *'
    }

    It 'a changed submodule has its own word' {
        Invoke-SfTestGit @('checkout', '--quiet', '-b', 'linked', 'main')
        Invoke-SfTestGit @('update-index', '--add', '--cacheinfo', "160000,$('a' * 40),lib")
        Invoke-SfTestGit @('commit', '--quiet', '-m', 'link')
        (Invoke-SfTestTool (New-SfTestTables -Files 'submodule lib') -Range 'main...linked').Out[0] | Should -BeExactly 'Report: complete'
    }

    It 'a range that git does not know, or with no change, is an error that says why, and never complete: <Range>' -ForEach @(
        @{ Range = 'main...none'; Why = 'git could not list the changed files of main...none *' }
        @{ Range = 'main...main'; Why = 'Not known: *' }
    ) {
        { Invoke-SfTestTool (New-SfTestTables -Files $script:all) -Range $Range } | Should -Throw -ExpectedMessage $Why
        Block-SfExternalCalls
    }
}
