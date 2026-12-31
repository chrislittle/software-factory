#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REVIEW-READS-ALL-1 (design section 5, What a reviewer read): the tables
# files-read and claims of a review report, and the rules that read them.
#
# What is proven here:
# - a report that leaves out a changed file, names a file that is not in the
#   change, or has no table is refused, and the answer names the file;
# - a report that passes holds no file read in part and no claim with no proof;
# - a file name is data: it makes no row, no line and no command text;
# - a list of changed files that can be cut short is Not known.
#
# Each file name with a special character is built from its code, so this file
# holds no character that nobody sees.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:fence = '`' * 3

    function New-SfTestFile {
        param([string]$Name, [string]$Status = 'modified', [int]$Changes = 3, [string]$Old)
        $f = [ordered]@{ filename = $Name; status = $Status; changes = $Changes }
        if ($Old) { $f['previous_filename'] = $Old }
        $f
    }
    function New-SfTestTables {
        <# A report with the rows of the two tables. $null leaves a table out. #>
        param([AllowNull()][string[]]$Files, [AllowNull()][string[]]$Claims = @('none'), [string]$Verdict = 'SHIP')
        $lines = @("Verdict: $Verdict", 'Gaming: solves the problem', '')
        if ($null -ne $Files) { $lines += @("$($script:fence)files-read") + $Files + @($script:fence) }
        if ($null -ne $Claims) { $lines += @("$($script:fence)claims") + $Claims + @($script:fence) }
        $lines -join "`n"
    }
    function Test-SfTestTables {
        param([string]$Report, [object[]]$Changed, [string]$Kind = 'reviewer')
        InModuleScope SoftwareFactory -Parameters @{ r = $Report; c = @{ files = $Changed }; k = $Kind } {
            param($r, $c, $k)
            $list = ConvertTo-SfReviewChangedFile -Compare $c
            if ($list.Reason) { throw "The test gave a list that is Not known: $($list.Reason)" }
            Test-SfReviewTable -Kind $k -Report $r -Files $list.Files
        }
    }
    function Get-SfTestShown { param([string]$Name) InModuleScope SoftwareFactory -Parameters @{ n = $Name } { param($n) ConvertTo-SfReviewFileName -Name $n } }
    function Assert-SfTestRefused {
        <# Refused, with exactly these problem lines. #>
        param($Answer, [string[]]$Problems)
        $Answer.Problem | Should -Not -BeNullOrEmpty
        @($Answer.Lines | Where-Object { $_.StartsWith('| ', [StringComparison]::Ordinal) }) | Should -Be $Problems
    }
    function Assert-SfTestTaken { param($Answer) @($Answer.Lines) -join "`n" | Should -BeNullOrEmpty; $Answer.Problem | Should -BeNullOrEmpty }
}
AfterAll { Unblock-SfExternalCalls }

Describe 'the table of the files (Test-SfReviewTable)' {
    BeforeAll {
        $script:three = @((New-SfTestFile 'src/a.ps1'), (New-SfTestFile 'src/old.ps1' -Status removed), (New-SfTestFile 'docs/new name.md' -Status renamed -Changes 0 -Old 'docs/b.md'))
    }

    It 'takes a complete report, with a deleted file, a renamed file and a space in a name: <Kind>' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'securityReviewer' }) {
        $verdict = @{ reviewer = 'SHIP'; securityReviewer = 'CLEAN' }[$Kind]
        Assert-SfTestTaken (Test-SfTestTables -Kind $Kind -Changed $script:three -Report (New-SfTestTables -Verdict $verdict -Files 'full src/a.ps1', 'deleted src/old.ps1', 'full docs/new name.md'))
    }

    It 'takes a report with Windows line ends, spaces before a row and empty rows' {
        $report = (New-SfTestTables -Files 'full src/a.ps1', '', '  deleted src/old.ps1  ', 'full docs/new name.md') -replace "`n", "`r`n"
        Assert-SfTestTaken (Test-SfTestTables -Changed $script:three -Report $report)
    }

    It 'takes a row with the old name of a renamed file, and never in place of the new name' {
        Assert-SfTestTaken (Test-SfTestTables -Changed $script:three -Report (New-SfTestTables -Files 'full src/a.ps1', 'deleted src/old.ps1', 'full docs/new name.md', 'deleted docs/b.md'))
        Assert-SfTestRefused (Test-SfTestTables -Changed $script:three -Report (New-SfTestTables -Files 'full src/a.ps1', 'deleted src/old.ps1', 'deleted docs/b.md')) @('| No row for this file: docs/new name.md')
    }

    It 'refuses a report that leaves out a changed file, and names it, also with <Verdict>' -ForEach @(@{ Verdict = 'SHIP' }, @{ Verdict = 'FIX FIRST' }) {
        Assert-SfTestRefused (Test-SfTestTables -Changed $script:three -Report (New-SfTestTables -Verdict $Verdict -Files 'full src/a.ps1', 'full docs/new name.md')) @('| No row for this file: src/old.ps1')
    }

    It 'names all the problems of one report in one answer, then the form' {
        $r = Test-SfTestTables -Changed $script:three -Report (New-SfTestTables -Files 'full src/a.ps1', 'full src/a.ps1', 'full src/x.ps1', 'read src/old.ps1' -Claims @())
        Assert-SfTestRefused $r @(
            '| Two rows for this file: src/a.ps1'
            '| This file is not in the change: src/x.ps1'
            '| Row 4 of files-read has no readable word or file name.'
            '| No row for this file: src/old.ps1'
            '| No row for this file: docs/new name.md'
            '| The claims table has no row.'
        )
        $r.Lines | Should -Contain "$($script:fence)files-read"
        $r.Lines | Should -Contain "$($script:fence)claims"
    }

    It 'a file name in another case is another file' {
        Assert-SfTestRefused (Test-SfTestTables -Changed @((New-SfTestFile 'src/A.ps1'), (New-SfTestFile 'src/a.ps1')) -Report (New-SfTestTables -Files 'full src/a.ps1')) @('| No row for this file: src/A.ps1')
        Assert-SfTestRefused (Test-SfTestTables -Changed @(New-SfTestFile 'src/a.ps1') -Report (New-SfTestTables -Files 'Full src/a.ps1')) @('| Row 1 of files-read has no readable word or file name.', '| No row for this file: src/a.ps1')
    }

    It 'refuses a report with <What>, and names each file' -ForEach @(
        @{ What = 'no table'; Text = 'all read'; Says = '| The report has no files-read table.' }
        @{ What = 'two tables'; Text = "<f>files-read`nfull src/a.ps1`n<f>`n<f>files-read`nfull src/a.ps1`n<f>"; Says = '| The report has two or more files-read tables.' }
        @{ What = 'a table with no end'; Text = "<f>files-read`nfull src/a.ps1"; Says = '| The files-read table has no last line.' }
    ) {
        $report = "Verdict: CLEAN`n" + $Text.Replace('<f>', $script:fence)
        Assert-SfTestRefused (Test-SfTestTables -Kind securityReviewer -Changed @(New-SfTestFile 'src/a.ps1') -Report $report) @($Says, '| No row for this file: src/a.ps1')
    }

    It 'takes deleted only for a file that GitHub lists as removed' {
        Assert-SfTestRefused (Test-SfTestTables -Changed @(New-SfTestFile 'src/a.ps1') -Report (New-SfTestTables -Files 'deleted src/a.ps1')) @('| GitHub does not list this file as removed: src/a.ps1')
    }

    It 'takes binary only for a file with no changed line' {
        Assert-SfTestTaken (Test-SfTestTables -Changed @(New-SfTestFile 'a.png' -Status added -Changes 0) -Report (New-SfTestTables -Files 'binary a.png'))
        Assert-SfTestRefused (Test-SfTestTables -Changed @(New-SfTestFile 'a.ps1' -Changes 1) -Report (New-SfTestTables -Files 'binary a.ps1')) @('| GitHub counts changed lines in this file, so it is not binary: a.ps1')
    }

    It 'takes generated with a verdict that passes' {
        Assert-SfTestTaken (Test-SfTestTables -Changed @(New-SfTestFile 'package-lock.json' -Changes 9000) -Report (New-SfTestTables -Files 'generated package-lock.json'))
    }

    It 'a file read in part: <Kind> with <Verdict> is <Want>' -ForEach @(
        @{ Kind = 'reviewer'; Verdict = 'SHIP'; Want = 'refused' }
        @{ Kind = 'securityReviewer'; Verdict = 'CLEAN'; Want = 'refused' }
        # Only the exact words FIX FIRST do not pass.
        @{ Kind = 'reviewer'; Verdict = ('FIX' + [char]0x200B + ' FIRST'); Want = 'refused' }
        @{ Kind = 'reviewer'; Verdict = 'FIX FIRST'; Want = 'taken' }
        @{ Kind = 'securityReviewer'; Verdict = 'FIX FIRST'; Want = 'taken' }
    ) {
        $r = Test-SfTestTables -Kind $Kind -Changed @(New-SfTestFile 'big.sql') -Report (New-SfTestTables -Verdict $Verdict -Files 'part big.sql')
        if ($Want -ceq 'taken') { Assert-SfTestTaken $r } else { Assert-SfTestRefused $r @('| The report passes, and the reviewer read this file in part: big.sql') }
    }
}

Describe 'the table of the claims (Test-SfReviewTable)' {
    BeforeAll {
        $script:guide = @((New-SfTestFile 'docs/guide.md'), (New-SfTestFile 'src/a.ps1'))
        $script:read = @('full docs/guide.md', 'full src/a.ps1')
    }

    It 'takes <_>' -ForEach @(
        'proved docs/guide.md:12 <- src/a.ps1:40'
        'proved docs/guide.md:12-19 <- src/not in the change.ps1:40-41'
        'proved docs/guide.md:12 <- https://docs.github.com/en/rest/commits/commits'
        'none'
    ) {
        Assert-SfTestTaken (Test-SfTestTables -Changed $script:guide -Report (New-SfTestTables -Files $script:read -Claims $_))
    }

    It 'refuses <Row>' -ForEach @(
        @{ Row = 'proved docs/guide.md:12 <- src/a.ps1'; Says = '| Row 1 of claims is not in the form of the table.' }
        @{ Row = 'proved docs/guide.md:12'; Says = '| Row 1 of claims is not in the form of the table.' }
        @{ Row = 'proved docs/guide.md <- src/a.ps1:4'; Says = '| Row 1 of claims is not in the form of the table.' }
        @{ Row = 'proved docs/guide.md:12 <- http://example.com'; Says = '| Row 1 of claims is not in the form of the table.' }
        @{ Row = 'docs/guide.md:12 <- src/a.ps1:4'; Says = '| Row 1 of claims is not in the form of the table.' }
        @{ Row = 'proved docs/other.md:12 <- src/a.ps1:4'; Says = '| This claim is in a file that is not in the change: docs/other.md' }
        @{ Row = 'not-proved docs/guide.md:12'; Says = '| The report passes, and a claim in this file has no proof: docs/guide.md' }
        @{ Row = 'not-proved docs/other.md:12'; Says = '| This claim is in a file that is not in the change: docs/other.md' }
    ) {
        Assert-SfTestRefused (Test-SfTestTables -Changed $script:guide -Report (New-SfTestTables -Files $script:read -Claims $Row)) @($Says)
    }

    It 'takes a claim with no proof when the verdict is FIX FIRST' {
        Assert-SfTestTaken (Test-SfTestTables -Changed $script:guide -Report (New-SfTestTables -Verdict 'FIX FIRST' -Files $script:read -Claims 'not-proved docs/guide.md:12', 'proved docs/guide.md:14 <- src/a.ps1:3'))
    }

    It 'refuses none beside a claim' {
        Assert-SfTestRefused (Test-SfTestTables -Changed $script:guide -Report (New-SfTestTables -Files $script:read -Claims 'none', 'proved docs/guide.md:14 <- src/a.ps1:3')) @('| Row 1 of claims is not in the form of the table.')
    }

    It 'a review with no claims table is refused, and a security pass needs none' {
        Assert-SfTestRefused (Test-SfTestTables -Changed $script:guide -Report (New-SfTestTables -Files $script:read -Claims $null)) @('| The report has no claims table.')
        $r = Test-SfTestTables -Kind securityReviewer -Changed $script:guide -Report (New-SfTestTables -Verdict CLEAN -Files $script:read -Claims $null)
        Assert-SfTestTaken $r
        (Test-SfTestTables -Kind securityReviewer -Changed $script:guide -Report 'Verdict: CLEAN').Lines -join "`n" | Should -Not -Match 'claims'
    }

    It 'finds the file of a claim when its name holds the arrow or a line number' {
        $name = 'docs/x:1 <- src/a.ps1:2.md'
        Assert-SfTestTaken (Test-SfTestTables -Changed @(New-SfTestFile $name) -Report (New-SfTestTables -Files "full $name" -Claims "proved ${name}:7 <- src/a.ps1:3"))
    }
}

Describe 'a file name is data' {
    It 'takes the name as git prints it, and as the refusal prints it: <What>' -ForEach @(
        @{ What = 'a letter outside ASCII'; Codes = 0x64, 0xE9, 0x2E, 0x6D, 0x64; Git = $null; Shown = $null }
        @{ What = 'a quote and a backslash'; Codes = 0x61, 0x22, 0x5C, 0x62; Git = '"a\"\\b"'; Shown = '"a\"\\b"' }
        @{ What = 'a line feed and a tab'; Codes = 0x61, 0x0A, 0x09, 0x62; Git = '"a\n\tb"'; Shown = '"a\012\011b"' }
        @{ What = 'a space at the end'; Codes = 0x61, 0x20; Git = '"a "'; Shown = '"a "' }
        @{ What = 'a zero width space'; Codes = 0x61, 0x200B, 0x62; Git = $null; Shown = '"a\342\200\213b"' }
        @{ What = 'a mark that turns the text'; Codes = 0x61, 0x202E, 0x62; Git = $null; Shown = '"a\342\200\256b"' }
        @{ What = 'an accent as a letter of its own'; Codes = 0x65, 0x301; Git = $null; Shown = '"e\314\201"' }
        @{ What = 'a blank letter'; Codes = 0x61, 0x3164; Git = $null; Shown = '"a\343\205\244"' }
        @{ What = 'a line separator'; Codes = 0x61, 0x2028, 0x62; Git = $null; Shown = '"a\342\200\250b"' }
    ) {
        $name = -join ($Codes | ForEach-Object { [char]$_ })
        $shownName = Get-SfTestShown $name
        $shownName | Should -BeExactly $(if ($Shown) { $Shown } else { $name })
        foreach ($row in $shownName, $(if ($Git) { $Git } else { $name })) {
            Assert-SfTestTaken (Test-SfTestTables -Changed @(New-SfTestFile $name) -Report (New-SfTestTables -Files "full $row"))
        }
    }

    It 'a name cannot make a row or a line of the answer' {
        $name = "a.md`nfull src/a.ps1`n" + $script:fence
        $r = Test-SfTestTables -Changed @((New-SfTestFile $name), (New-SfTestFile 'src/a.ps1')) -Report (New-SfTestTables -Files 'full src/a.ps1')
        Assert-SfTestRefused $r @('| No row for this file: "a.md\012full src/a.ps1\012```"')
        @($r.Lines | Where-Object { $_ -match "`n" }).Count | Should -Be 0
    }

    It 'a name of the report that is not in the change is shown with the same escapes' {
        $r = Test-SfTestTables -Changed @(New-SfTestFile 'a') -Report (New-SfTestTables -Files 'full a', ('full x' + [char]0x202E + 'y'))
        Assert-SfTestRefused $r @('| This file is not in the change: "x\342\200\256y"')
    }

    It 'refuses a row whose quoted name is not in the form of git: <_>' -ForEach @('"a', '"a\q"', '"a"b"', '"\377"', '"\400"') {
        (Test-SfTestTables -Changed @(New-SfTestFile 'a') -Report (New-SfTestTables -Files 'full a', "full $_")).Lines[0] | Should -BeExactly '| Row 2 of files-read has no readable word or file name.'
    }

    It 'the lines of a very long answer have a limit, and say how many problems they leave out' {
        $many = @(1..299 | ForEach-Object { New-SfTestFile ("$_/" + 'x' * 3000) })
        $r = Test-SfTestTables -Changed $many -Report (New-SfTestTables -Files @())
        ($r.Lines -join "`n").Length | Should -BeLessThan 25000
        $shownCount = @($r.Lines | Where-Object { $_.StartsWith('| No row', [StringComparison]::Ordinal) }).Count
        $shownCount | Should -BeGreaterThan 3
        $r.Lines | Should -Contain "| $(299 - $shownCount) more problems are not in this answer."
    }
}

Describe 'the list of the changed files (ConvertTo-SfReviewChangedFile)' {
    It 'is Not known: <What>' -ForEach @(
        @{ What = 'no answer'; Compare = $null }
        @{ What = 'an answer with no list'; Compare = @{ status = 'ahead' } }
        @{ What = 'an empty list'; Compare = @{ files = @() } }
        @{ What = 'a file with no name'; Compare = @{ files = @(@{ status = 'added'; changes = 1 }) } }
        @{ What = 'a file with no status'; Compare = @{ files = @(@{ filename = 'a'; changes = 1 }) } }
        @{ What = 'a file with no count of changed lines'; Compare = @{ files = @(@{ filename = 'a'; status = 'added' }) } }
        @{ What = 'one file two times'; Compare = @{ files = @(@{ filename = 'a'; status = 'added'; changes = 1 }, @{ filename = 'a'; status = 'removed'; changes = 1 }) } }
        @{ What = '300 files'; Compare = @{ files = @(1..300 | ForEach-Object { @{ filename = "$_"; status = 'added'; changes = 1 } }) } }
    ) {
        $r = InModuleScope SoftwareFactory -Parameters @{ c = $Compare } { param($c) ConvertTo-SfReviewChangedFile -Compare $c }
        $r.Reason | Should -Not -BeNullOrEmpty
        $r.Files | Should -BeNullOrEmpty
        if ($What -ceq '300 files') { $r.Reason | Should -Match 'Split the item into smaller items\.$' }
    }

    It 'a list of 299 files is read' {
        $r = InModuleScope SoftwareFactory { ConvertTo-SfReviewChangedFile -Compare @{ files = @(1..299 | ForEach-Object { @{ filename = "$_"; status = 'added'; changes = 1 } }) } }
        $r.Reason | Should -BeNullOrEmpty
        $r.Files.Count | Should -Be 299
    }
}

Describe 'the tables without the report (Remove-SfReviewTable)' {
    It 'takes out the two tables, and leaves each other line' {
        $report = "Verdict: SHIP`n- a.ps1:1 - One. Impact: Low.`n" + (New-SfTestTables -Files 'full a.ps1') + "`nlast"
        $left = InModuleScope SoftwareFactory -Parameters @{ r = $report } { param($r) Remove-SfReviewTable -Report $r }
        $left | Should -BeExactly "Verdict: SHIP`n- a.ps1:1 - One. Impact: Low.`nVerdict: SHIP`nGaming: solves the problem`n`n`n`nlast"
    }
    It 'leaves a table with no end as it is' {
        $report = "x`n$($script:fence)claims`nnone"
        InModuleScope SoftwareFactory -Parameters @{ r = $report } { param($r) Remove-SfReviewTable -Report $r } | Should -BeExactly $report
    }
}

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

    It 'a range that git does not know, or with no change, is an error and never complete: <_>' -ForEach @('main...none', 'main...main') {
        { Invoke-SfTestTool (New-SfTestTables -Files $script:all) -Range $_ } | Should -Throw
        Block-SfExternalCalls
    }

    It 'a list with 300 files from git is complete' {
        $status = -join (1..300 | ForEach-Object { "A$([char]0)f$_$([char]0)" })
        $count = -join (1..300 | ForEach-Object { "1$([char]9)0$([char]9)f$_$([char]0)" })
        $r = InModuleScope SoftwareFactory -Parameters @{ s = $status; n = $count } { param($s, $n) ConvertTo-SfReviewChangedFile -Compare (ConvertFrom-SfGitChangedFile -NameStatus $s -NumStat $n) -Complete }
        $r.Files.Count | Should -Be 300
    }

    It 'two lists of git that do not have the same files are Not known' {
        $nul = [char]0
        foreach ($count in "1`t0`tb$nul", "1`t0`ta${nul}1`t0`tb$nul", '') {
            InModuleScope SoftwareFactory -Parameters @{ s = "A${nul}a$nul"; n = $count } { param($s, $n) ConvertFrom-SfGitChangedFile -NameStatus $s -NumStat $n } | Should -BeNullOrEmpty
        }
    }
}
