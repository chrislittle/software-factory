#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-WORKER-PATH-1 (design section 7, How a worker starts, the place pc):
# the worker folder of a PC worker, the path limit before the claim, and the
# reason of a clone that fails.
#
# What is proven here:
# - the worker folder stays at a fixed length for long owner, repository and
#   work type names, and differs for each worker;
# - a clone path over the limit gives a reason, and one at the limit none;
# - the words of a clone that fails: a path that is too long, git's first
#   line (cleaned), a time limit, or git that did not run;
# - the boundary keeps git's error text, from a real child process;
# - the tests of a start on the PC pass with a long temporary folder path
#   (SF-TEST-PATH-LENGTH-1).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:root = Join-Path $TestDrive 'workers'
    $script:commitA = 'a' * 40
    $script:commitB = 'b' * 40
    function Get-SfTestFolder {
        param([string]$Repository = 'contoso/target', [long]$Job = 7, [string]$WorkType = 'claude-code-pc-builder', [string]$Kind = 'builder', [int]$Round = 1, [AllowNull()][string]$StartCommit = $null, [string]$Root = $script:root)
        $worker = [ordered]@{ workType = $WorkType; kind = $Kind; round = $Round; startCommit = $(if ($StartCommit) { $StartCommit } else { $null }) }
        InModuleScope SoftwareFactory -Parameters @{ r = $Root; repoName = $Repository; j = $Job; w = $worker } {
            param($r, $repoName, $j, $w)
            Get-SfPcWorkerFolder -Root $r -Repository $repoName -Job $j -Worker $w
        }
    }
    function Get-SfTestWords {
        param([System.Collections.IDictionary]$Data)
        InModuleScope SoftwareFactory -Parameters @{ d = $Data } { param($d) Get-SfPcCloneFailureWords -Data $d }
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'the worker folder (Get-SfPcWorkerFolder)' {
    It 'stays at a fixed length for long owner, repository and work type names: <Kind>' -ForEach @(
        # The part after the root: separator, 12 characters of the job folder,
        # separator, the kind, "-<round>-", 8 characters.
        @{ Kind = 'builder'; Length = 1 + 12 + 1 + 'builder'.Length + 3 + 8 }
        @{ Kind = 'reviewer'; Length = 1 + 12 + 1 + 'reviewer'.Length + 3 + 8 }
        @{ Kind = 'security-reviewer'; Length = 1 + 12 + 1 + 'security-reviewer'.Length + 3 + 8 }
    ) {
        $longRepo = ('o' * 39) + '/' + ('r' * 100)
        $longType = (@('t' * 30) * 3) -join '-'
        $short = Get-SfTestFolder -Kind $Kind -StartCommit $script:commitA
        $long = Get-SfTestFolder -Repository $longRepo -Job 9999999999 -WorkType $longType -Kind $Kind -Round 3 -StartCommit $script:commitA
        ($short.Length - $script:root.Length) | Should -Be $Length
        ($long.Length - $script:root.Length) | Should -Be $Length
        $long.StartsWith($script:root) | Should -BeTrue
        # The longest is 42: security reviewer.
        ($long.Length - $script:root.Length) | Should -BeLessOrEqual 42
    }

    It 'has only lower-case letters, digits and dashes after the root, and the kind and the round in the last part' {
        $folder = Get-SfTestFolder -Repository 'Contoso-Org/Target.Repo_1' -Kind 'security-reviewer' -Round 2 -StartCommit $script:commitA
        $rest = $folder.Substring($script:root.Length).TrimStart('/', '\')
        $parts = $rest.Split([char[]]@('/', '\'))
        $parts.Count | Should -Be 2
        $parts[0] | Should -Match '^[0-9a-f]{12}$'
        $parts[1] | Should -Match '^security-reviewer-2-[0-9a-f]{8}$'
    }

    It 'gives the same folder for the same worker, each time it is asked: the status and the stop script find the start''s folder' {
        $a = Get-SfTestFolder -StartCommit $script:commitA
        $b = Get-SfTestFolder -StartCommit $script:commitA
        $b | Should -BeExactly $a
    }

    It 'reads the repository with no case: GitHub gives one repository for both spellings' {
        (Get-SfTestFolder -Repository 'Contoso/Target') | Should -BeExactly (Get-SfTestFolder -Repository 'contoso/target')
    }

    It 'gives another folder when only <Name> differs' -ForEach @(
        @{ Name = 'the repository'; Other = @{ Repository = 'contoso/other' } }
        @{ Name = 'the owner'; Other = @{ Repository = 'fabrikam/target' } }
        @{ Name = 'the job'; Other = @{ Job = 8 } }
        @{ Name = 'the work type'; Other = @{ WorkType = 'copilot-cli-pc-builder' } }
        @{ Name = 'the kind'; Other = @{ Kind = 'reviewer' } }
        @{ Name = 'the round'; Other = @{ Round = 2 } }
        @{ Name = 'the start commit'; Other = @{ StartCommit = 'b' * 40 } }
    ) {
        $base = @{ Repository = 'contoso/target'; Job = 7; WorkType = 'claude-code-pc-builder'; Kind = 'builder'; Round = 1; StartCommit = 'a' * 40 }
        $changed = $base.Clone()
        foreach ($k in $Other.Keys) { $changed[$k] = $Other[$k] }
        $one = Get-SfTestFolder @base
        $two = Get-SfTestFolder @changed
        $two | Should -Not -BeExactly $one
    }

    It 'gives another folder for no start commit and a start commit' {
        (Get-SfTestFolder -StartCommit $null) | Should -Not -BeExactly (Get-SfTestFolder -StartCommit $script:commitA)
    }

    It 'puts the workers of one job in one job folder, and the jobs in different job folders' {
        $builder = Get-SfTestFolder -Kind builder
        $reviewer = Get-SfTestFolder -Kind reviewer -StartCommit $script:commitB
        $otherJob = Get-SfTestFolder -Job 8
        [System.IO.Path]::GetDirectoryName($reviewer) | Should -BeExactly ([System.IO.Path]::GetDirectoryName($builder))
        [System.IO.Path]::GetDirectoryName($otherJob) | Should -Not -BeExactly ([System.IO.Path]::GetDirectoryName($builder))
    }

    It 'refuses <Name>: the fixed length holds only for the kinds and rounds of a start record' -ForEach @(
        @{ Name = 'a kind that is not a worker kind'; Kind = 'builder-with-a-very-long-name'; Round = 1 }
        @{ Name = 'round 0'; Kind = 'builder'; Round = 0 }
        @{ Name = 'round 4'; Kind = 'builder'; Round = 4 }
    ) {
        { Get-SfTestFolder -Kind $Kind -Round $Round } | Should -Throw
    }
}

Describe 'the path limit before the claim (Get-SfPcWorkerPathProblem)' {
    BeforeAll {
        function Get-SfTestProblem {
            param([string]$Folder)
            InModuleScope SoftwareFactory -Parameters @{ f = $Folder } { param($f) Get-SfPcWorkerPathProblem -Folder $f }
        }
        $script:limit = InModuleScope SoftwareFactory { (Get-SfPcWorkerLimits).ClonePathChars }
        $script:sep = [System.IO.Path]::DirectorySeparatorChar
    }

    It 'the limit is 160 characters for the path of the clone' {
        $script:limit | Should -Be 160
    }

    It 'a clone path of exactly the limit has no problem' {
        # The clone path is the folder, a separator and "clone".
        $folder = $script:sep + ('a' * ($script:limit - 'clone'.Length - 2))
        (Join-Path $folder 'clone').Length | Should -Be $script:limit
        Get-SfTestProblem -Folder $folder | Should -BeNullOrEmpty
    }

    It 'a clone path one character over the limit gives the reason, with both lengths' {
        $folder = $script:sep + ('a' * ($script:limit - 'clone'.Length - 1))
        (Join-Path $folder 'clone').Length | Should -Be ($script:limit + 1)
        $words = Get-SfTestProblem -Folder $folder
        $words | Should -BeExactly "The path of the clone is $($script:limit + 1) characters long, and the limit is $($script:limit). Set SF_PC_WORKER_ROOT to a shorter full path. The command posted no claim."
    }
}

Describe 'the words of a clone that failed (Get-SfPcCloneFailureWords)' {
    It 'git that says GIT_DIR too big gives: the folder path is too long' {
        # Measured on Windows 11 on 2026-12-05 (SF-PC-WORKER-SANDBOX-1).
        $text = "fatal: '`$GIT_DIR' too big`nfatal: remote helper 'https' aborted session`n"
        Get-SfTestWords -Data @{ GitError = $text; GitErrorRead = $true } | Should -BeExactly 'git refused the clone: the folder path is too long. Set SF_PC_WORKER_ROOT to a shorter full path.'
    }

    It 'git that says <Name> gives: a path in the clone is too long, not the folder' -ForEach @(
        @{ Name = 'a file name that is too long'; Text = "error: unable to create file src/a.txt: Filename too long`n" }
        @{ Name = 'a path that is too long'; Text = "fatal: could not create work tree dir 'x': Path too long`n" }
    ) {
        Get-SfTestWords -Data @{ GitError = $Text; GitErrorRead = $true } | Should -BeExactly 'git refused the clone: a path in the clone is too long. Set SF_PC_WORKER_ROOT to a shorter full path.'
    }

    It 'another failure keeps the first line of the git error, as data in quotes' {
        $text = "`n  fatal: Remote branch main not found in upstream origin  `nsecond line`n"
        Get-SfTestWords -Data @{ GitError = $text } | Should -BeExactly 'git clone failed. git said: "fatal: Remote branch main not found in upstream origin".'
    }

    It 'the first line loses control characters and double quotes, and is cut at 200 characters' {
        $esc = [string][char]27
        $text = 'fatal: "x"' + $esc + '[31m red' + [string][char]0x202E + ('z' * 400)
        $words = Get-SfTestWords -Data @{ GitError = $text }
        $words | Should -Not -Match '[\p{Cc}\p{Cf}]'
        $words.StartsWith('git clone failed. git said: "fatal: ''x''[31m redz') | Should -BeTrue
        $inner = $words.Substring('git clone failed. git said: "'.Length)
        $inner = $inner.Substring(0, $inner.Length - 2)
        $inner.Length | Should -Be 200
        $inner.EndsWith('...') | Should -BeTrue
    }

    It 'git that gave no error text says so' {
        Get-SfTestWords -Data @{ GitError = "  `n "; GitErrorRead = $true } | Should -BeExactly 'git clone failed, and git gave no error text.'
    }

    It 'no text from a read that did not reach its end is Not known, never "no error text": <Name>' -ForEach @(
        @{ Name = 'the read did not end'; Read = $false }
        @{ Name = 'no word on the read'; Read = $null }
    ) {
        $data = @{ GitError = '' }
        if ($null -ne $Read) { $data['GitErrorRead'] = $Read }
        Get-SfTestWords -Data $data | Should -BeExactly 'git clone failed. Not known: the command could not read the error text of git.'
    }

    It 'lines that git wrote count, also when the read did not reach its end' {
        Get-SfTestWords -Data @{ GitError = "fatal: the reason`n"; GitErrorRead = $false } | Should -BeExactly 'git clone failed. git said: "fatal: the reason".'
    }

    It 'a clone that ran out of time says so' {
        Get-SfTestWords -Data @{ TimedOut = $true } | Should -BeExactly 'git clone did not end within its time limit.'
    }

    It 'a failure with no git result says that git did not run: <Name>' -ForEach @(
        @{ Name = 'empty data'; Data = @{} }
        @{ Name = 'no data'; Data = $null }
    ) {
        Get-SfTestWords -Data $Data | Should -BeExactly 'The command could not run git.'
    }
}

Describe 'the clone keeps the error text of git (Copy-SfPcRepository, Invoke-SfPcCloneProcess)' {
    It 'a clone that fails throws with the error text of git in the exception data' {
        Mock -ModuleName SoftwareFactory Invoke-SfPcCloneProcess { [pscustomobject]@{ ExitCode = 128; ErrorText = "fatal: '`$GIT_DIR' too big`n"; ErrorRead = $true } }
        $caught = $null
        try { InModuleScope SoftwareFactory -Parameters @{ d = (Join-Path $TestDrive 'c1') } { param($d) Copy-SfPcRepository -Repository 'contoso/target' -Branch main -Destination $d -TimeoutSeconds 10 } }
        catch { $caught = $_ }
        $caught | Should -Not -BeNullOrEmpty
        $caught.Exception.Data['GitError'] | Should -BeExactly "fatal: '`$GIT_DIR' too big`n"
        $caught.Exception.Message | Should -BeExactly 'git clone failed with exit code 128.'
        $caught.Exception.Data['GitErrorRead'] | Should -BeTrue
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcCloneProcess -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq "clone --quiet --branch main -- https://github.com/contoso/target.git $(Join-Path $TestDrive 'c1')" -and $TimeoutSeconds -eq 10
        }
    }

    It 'a clone that ends with exit code 0 throws nothing' {
        Mock -ModuleName SoftwareFactory Invoke-SfPcCloneProcess { [pscustomobject]@{ ExitCode = 0; ErrorText = '' } }
        { InModuleScope SoftwareFactory -Parameters @{ d = (Join-Path $TestDrive 'c2') } { param($d) Copy-SfPcRepository -Repository 'contoso/target' -Branch main -Destination $d -TimeoutSeconds 10 } } | Should -Not -Throw
    }

    It 'a clone that ran out of time throws with TimedOut in the exception data' {
        Mock -ModuleName SoftwareFactory Invoke-SfPcCloneProcess { [pscustomobject]@{ ExitCode = $null; ErrorText = ''; TimedOut = $true } }
        $caught = $null
        try { InModuleScope SoftwareFactory -Parameters @{ d = (Join-Path $TestDrive 'c3') } { param($d) Copy-SfPcRepository -Repository 'contoso/target' -Branch main -Destination $d -TimeoutSeconds 10 } }
        catch { $caught = $_ }
        $caught.Exception.Data['TimedOut'] | Should -BeTrue
        $caught.Exception.Data.Contains('GitError') | Should -BeFalse
    }

    It 'the process runner gives the exit code and the error text of a real child process' {
        $pwsh = (Get-Process -Id $PID).Path
        $code = '[Console]::Error.WriteLine("fatal: the first line"); [Console]::Error.WriteLine("the second line"); [Console]::Out.WriteLine("out"); exit 7'
        $ran = InModuleScope SoftwareFactory -Parameters @{ f = $pwsh; c = $code } { param($f, $c) Invoke-SfPcCloneProcess -FilePath $f -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', $c) -TimeoutSeconds 60 }
        $ran.ExitCode | Should -Be 7
        $ran.TimedOut | Should -BeFalse
        $ran.ErrorRead | Should -BeTrue
        ($ran.ErrorText -split "`r?`n")[0] | Should -BeExactly 'fatal: the first line'
        $ran.ErrorText | Should -Match 'the second line'
        $ran.ErrorText | Should -Not -Match '\bout\b'
    }

    It 'the process runner keeps at most 8000 characters of the error text' {
        $pwsh = (Get-Process -Id $PID).Path
        $ran = InModuleScope SoftwareFactory -Parameters @{ f = $pwsh } { param($f) Invoke-SfPcCloneProcess -FilePath $f -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', '[Console]::Error.Write(''e'' * 20000); exit 1') -TimeoutSeconds 60 }
        $ran.ExitCode | Should -Be 1
        $ran.ErrorText.Length | Should -Be 8000
    }

    It 'a read of the error text that did not reach its end gives GitErrorRead false in the exception data' {
        Mock -ModuleName SoftwareFactory Invoke-SfPcCloneProcess { [pscustomobject]@{ ExitCode = 3; ErrorText = ''; ErrorRead = $false; TimedOut = $false } }
        $caught = $null
        try { InModuleScope SoftwareFactory -Parameters @{ d = (Join-Path $TestDrive 'c4') } { param($d) Copy-SfPcRepository -Repository 'contoso/target' -Branch main -Destination $d -TimeoutSeconds 10 } }
        catch { $caught = $_ }
        $caught.Exception.Data['GitErrorRead'] | Should -BeFalse
        $caught.Exception.Data['GitError'] | Should -BeExactly ''
    }

    It 'the process runner keeps the lines that git wrote when a child of git holds the error pipe open, and says the read did not end' {
        # The review of 2026-12-08 measured this: a read to the end gave
        # nothing, and the words said git gave no error text.
        $pwsh = (Get-Process -Id $PID).Path
        $pidFile = Join-Path $TestDrive 'held-open.pid'
        $code = @'
[Console]::Error.WriteLine("fatal: the real reason")
$s = [System.Diagnostics.ProcessStartInfo]::new($args[0])
foreach ($w in '-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 40') { $s.ArgumentList.Add($w) }
$s.UseShellExecute = $false
$s.CreateNoWindow = $true
$held = [System.Diagnostics.Process]::Start($s)
[System.IO.File]::WriteAllText($args[1], [string]$held.Id)
exit 3
'@
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $ran = InModuleScope SoftwareFactory -Parameters @{ f = $pwsh; c = $code; a = $pwsh; b = $pidFile } { param($f, $c, $a, $b) Invoke-SfPcCloneProcess -FilePath $f -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', "& { $c } '$a' '$b'") -TimeoutSeconds 60 }
            $clock.Stop()
            $ran.ExitCode | Should -Be 3
            $ran.TimedOut | Should -BeFalse
            $ran.ErrorRead | Should -BeFalse
            ($ran.ErrorText -split "`r?`n")[0] | Should -BeExactly 'fatal: the real reason'
            # It waits 5 seconds after the exit, not for the 40 of the child.
            $clock.Elapsed.TotalSeconds | Should -BeLessThan 30
        }
        finally {
            if ([System.IO.File]::Exists($pidFile)) {
                $heldId = [int][System.IO.File]::ReadAllText($pidFile)
                Get-Process -Id $heldId -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'the process runner ends a child that runs past the time limit, and says TimedOut' {
        $pwsh = (Get-Process -Id $PID).Path
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $ran = InModuleScope SoftwareFactory -Parameters @{ f = $pwsh } { param($f) Invoke-SfPcCloneProcess -FilePath $f -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 60') -TimeoutSeconds 2 }
        $clock.Stop()
        $ran.TimedOut | Should -BeTrue
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 30
    }
}

Describe 'the tests of a start on the PC and the length of the temporary folder path (SF-TEST-PATH-LENGTH-1)' {
    It 'PcWorkerStart.Tests.ps1 passes with a temporary folder path of 73 characters, and leaves no folder in it' {
        # On the PC that measured the failure, the temporary folder path has
        # 33 characters and the clone path had 149. 73 is 40 more. The test
        # file runs in a child process, because Pester and the module read
        # the temporary folder of their own process.
        $temp = [System.IO.Path]::GetTempPath().TrimEnd('/', '\')
        # Straight in the temporary folder, not in TestDrive: TestDrive adds
        # 37 characters, so the length would depend on this PC again.
        $deep = (Join-Path $temp ([guid]::NewGuid().ToString('n').Substring(0, 8))).PadRight(73, 'd')
        $null = New-Item -ItemType Directory -Path $deep -ErrorAction Stop
        try {
            $deep.Length | Should -BeGreaterOrEqual 73
            $child = Join-Path $TestDrive 'deep-temp.ps1'
            [System.IO.File]::WriteAllText($child, @'
param([string]$Runner)
"The temporary folder: $([System.IO.Path]::GetTempPath())"
& $Runner -TestsOnly -TestPath tests/unit/PcWorkerStart.Tests.ps1
exit $LASTEXITCODE
'@)
            $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
            foreach ($word in '-NoProfile', '-NonInteractive', '-File', $child, '-Runner', (Join-Path $script:repoRoot 'tools/Invoke-SfTests.ps1')) { $start.ArgumentList.Add($word) }
            foreach ($name in 'TMP', 'TEMP', 'TMPDIR') { $start.Environment[$name] = $deep }
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.RedirectStandardOutput = $true
            $start.RedirectStandardError = $true
            $process = [System.Diagnostics.Process]::Start($start)
            try {
                $out = $process.StandardOutput.ReadToEndAsync()
                $err = $process.StandardError.ReadToEndAsync()
                $ended = $process.WaitForExit(300000)
                if (-not $ended) { $process.Kill($true); $null = $process.WaitForExit(10000) }
                $ended | Should -BeTrue -Because 'the child run has a limit of 300 seconds'
                $text = $out.Result + $err.Result
                # The child must really use the long path, or its pass proves nothing.
                $text | Should -Match ([regex]::Escape((Split-Path $deep -Leaf)))
                $process.ExitCode | Should -Be 0 -Because $text.Substring([Math]::Max(0, $text.Length - 4000))
                $text | Should -Match 'Tests Passed: [1-9]'
            }
            finally { $process.Dispose() }
            # The worker folders and the TestDrive of the child are gone.
            @(Get-ChildItem -LiteralPath $deep -Directory -Force | ForEach-Object Name) | Should -BeNullOrEmpty
        }
        finally { Remove-Item -LiteralPath $deep -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
