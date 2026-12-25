#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-RESULT-STEP-1, second model review: the text that ties a CI run to the
# commit, the workflow file and its result is compared character by character
# (design section 5, Merging). PowerShell's -ceq ignores some characters that
# nobody sees, for example U+200B, and a hashtable literal ignores case. So a
# run of ci<U+200B>.yml counted as a run of ci.yml, and the text of CI.yml was
# read as the text of ci.yml.
#
# Each case goes the whole way: GitHub's answers at the mocked boundary, the
# merge proof with its schema, the guard. The answers that nobody changed are
# allowed, so what stops a case is its own planted text.
BeforeDiscovery {
    $script:hidden = @(@{ Mark = [string][char]0x200B; Name = 'U+200B' }, @{ Mark = [string][char]0x00AD; Name = 'U+00AD' })
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    . (Join-Path $PSScriptRoot '_MergeProofAnswers.ps1')

    $script:folder = '.github/workflows'
    $script:refusedRun = "CI result: no run of the CI workflow by GitHub Actions is on commit $($script:head.Substring(0, 7))."

    function Get-SfTestReasonText {
        <# "allow", or each reason of the guard as "outcome: text". #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Proof)
        $decision = Invoke-SfTestGuardOn $Proof
        if ($decision.decision -ceq 'allow') { return 'allow' }
        @($decision.reasons | ForEach-Object { '{0}: {1}' -f $_.outcome, $_.text })
    }
    function Set-SfTestWorkflowFile {
        <# Workflow files in GitHub's answers: on main (with the list of the folder) and at the head. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [Parameter(Mandatory)][object[]]$File)
        $Answers[$script:keys.workflows] = @($File | ForEach-Object { @{ name = $_.Name; path = "$script:folder/$($_.Name)"; type = 'file' } })
        foreach ($f in $File) {
            $path = "$script:folder/$($f.Name)"
            $Answers["$script:repo/contents/${path}?ref=$script:mainHead"] = New-SfTestContent -Path $path -Text $f.Main
            $Answers["$script:repo/contents/${path}?ref=$script:head"] = New-SfTestContent -Path $path -Text $f.Head
        }
    }
    function Set-SfTestRunPath {
        <# The workflow file of every recorded run, on the head and on main. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [Parameter(Mandatory)][string]$Path, [string[]]$On = @('headRuns', 'mainRuns'))
        foreach ($key in $On) { foreach ($run in $Answers[$script:keys[$key]][0].workflow_runs) { $run.path = $Path } }
    }
    # A workflow that no rule asks about: it has no CI result job.
    $script:plain = "on: push`njobs:`n  a:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./a.sh`n"
}

Describe 'a text that only looks the same does not open the guard' {

    It 'allows the answers that nobody changed' {
        Get-SfTestReasonText (Invoke-SfTestProof (New-SfTestPassingAnswers)) | Should -BeExactly 'allow'
    }

    It 'refuses when the runs on the head are of a workflow file whose name has <Name> in it' -ForEach $script:hidden {
        # The head stops the trigger of ci.yml and adds a second file that
        # looks the same. Its CI result job runs `exit 0`.
        $answers = New-SfTestPassingAnswers
        $like = "$script:folder/ci$Mark.yml"
        ($like -ceq $script:ciPath) | Should -BeTrue -Because 'this is the compare that does not see the character'
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $text.Contains("on:`n  push:`n  pull_request:`n") | Should -BeTrue -Because 'the planted trigger must apply'
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text $text.Replace("on:`n  push:`n  pull_request:`n", "on:`n  workflow_dispatch:`n")
        Set-SfTestRunPath $answers $like -On headRuns
        $proof = Invoke-SfTestProof $answers
        Get-SfTestReasonText $proof | Should -BeExactly @("refused: $script:refusedRun")
        # The proof says what GitHub said: the good job, and runs of the other file.
        $proof.ciWorkflowPath.Length | Should -Be $script:ciPath.Length
        $proof.ciResultJob.found | Should -BeTrue
        @($proof.ciResult.workflowRuns)[0].workflowPath.Length | Should -Be ($script:ciPath.Length + 1)
    }

    It 'refuses when only the workflow run list, or only the CI result list, is of that file' {
        foreach ($list in 'runs', 'workflowRuns') {
            $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
            foreach ($run in $proof.ciResult[$list]) { $run.workflowPath = "$script:folder/ci$([char]0x200B).yml" }
            $said = @(Get-SfTestReasonText $proof)
            $said.Count | Should -Be 1 -Because $list
            $said[0] | Should -BeLike 'refused: CI result: no * is on commit *.' -Because $list
        }
    }

    It 'reads the CI workflow at the head by its exact name, when main has CI.yml and ci.yml' {
        $good = ConvertTo-SfTestText (New-SfTestAnswers)[$script:keys.ciHead]
        $find = "run: |`n          `$needs ="
        $good.Contains($find) | Should -BeTrue -Because 'the planted change must apply'
        $bad = $good.Replace($find, "run: |`n          exit 0`n          `$needs =")
        foreach ($head in $good, $bad) {
            $answers = New-SfTestPassingAnswers
            # ci.yml is last in the list, so it took the place of CI.yml.
            Set-SfTestWorkflowFile $answers @(
                @{ Name = 'CI.yml'; Main = $good; Head = $head }
                @{ Name = 'ci.yml'; Main = $script:plain; Head = $script:plain })
            Set-SfTestRunPath $answers "$script:folder/CI.yml"
            $proof = Invoke-SfTestProof $answers
            $proof.ciWorkflowPath | Should -BeExactly "$script:folder/CI.yml"
            $proof.ciResultJob.found | Should -BeTrue
            $want = if ($head -ceq $good) { @() } else { @('step') }
            @($proof.ciResultJob.differences) | Should -Be $want
            $said = @(Get-SfTestReasonText $proof)
            if ($head -ceq $good) { $said | Should -Be @('allow') } else { $said.Count | Should -Be 1; $said[0] | Should -BeLike 'refused: *' }
        }
    }

    It 'refuses the changed job of CI.yml when ci.yml holds a good one that main does not have' {
        # The attack itself: the head puts the good job into ci.yml.
        $good = ConvertTo-SfTestText (New-SfTestAnswers)[$script:keys.ciHead]
        $bad = $good.Replace("run: |`n          `$needs =", "run: |`n          exit 0`n          `$needs =")
        $answers = New-SfTestPassingAnswers
        Set-SfTestWorkflowFile $answers @(
            @{ Name = 'CI.yml'; Main = $good; Head = $bad }
            @{ Name = 'ci.yml'; Main = $script:plain; Head = $good })
        Set-SfTestRunPath $answers "$script:folder/CI.yml"
        $proof = Invoke-SfTestProof $answers
        $said = @(Get-SfTestReasonText $proof)
        $said.Count | Should -Be 1
        $said[0] | Should -BeLike 'refused: *'
        @($proof.ciResultJob.differences) | Should -Be @('step')
    }

    It 'is Not known when two files on main with the job differ only in <What>' -ForEach @(
        @{ What = 'case'; Other = 'CI.yml' }, @{ What = 'a character that nobody sees'; Other = "ci$([char]0x200B).yml" }
    ) {
        $good = ConvertTo-SfTestText (New-SfTestAnswers)[$script:keys.ciHead]
        $answers = New-SfTestPassingAnswers
        Set-SfTestWorkflowFile $answers @(@{ Name = 'ci.yml'; Main = $good; Head = $good }, @{ Name = $Other; Main = $good; Head = $good })
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeNullOrEmpty
        @(Get-SfTestReasonText $proof | Where-Object { $_ -clike 'notKnown: CI result: *' }).Count | Should -BeGreaterThan 0
    }

    It 'takes the file at the head only from one entry with the exact path' {
        $answers = New-SfTestPassingAnswers
        $null = Invoke-SfTestProof $answers
        $fields = InModuleScope SoftwareFactory -Parameters @{ path = $script:ciPath; z = [string][char]0x200B } {
            param($path, $z)
            $read = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
            $file = $read.headWorkflowFiles[0].file
            $file.found | Should -BeTrue
            foreach ($entries in @(
                    , @(@{ path = $path; file = $file })
                    , @(@{ path = $path.ToUpperInvariant(); file = $file })
                    , @(@{ path = "$path$z"; file = $file })
                    , @(@{ path = $path; file = $file }, @{ path = $path; file = $file })
                    , @('text')
                    # A plain hashtable ignores case, so it is no answer here.
                    @{ $path = $file }
                )) {
                $read.headWorkflowFiles = $entries
                $null -ne (New-SfMergeProof -Answers $read).ciResultJob
            }
        }
        $fields | Should -Be @($true, $false, $false, $false, $false, $false)
    }

    It 'refuses a <Field> that has <Name> in it, on <Where>' -ForEach @(
        foreach ($h in @(@{ Mark = [string][char]0x200B; Name = 'U+200B' }, @{ Mark = [string][char]0x00AD; Name = 'U+00AD' })) {
            foreach ($field in 'status', 'conclusion') { foreach ($where in 'the CI result job', 'the workflow run') { @{ Field = $field; Where = $where; Mark = $h.Mark; Name = $h.Name } } }
        }
    ) {
        $answers = New-SfTestPassingAnswers
        $item = if ($Where -ceq 'the workflow run') { $answers[$script:keys.headRuns][0].workflow_runs[0] }
        else { @($answers[$script:keys.headJobsPull][0].jobs | Where-Object { $_.name -ceq 'CI result' })[0] }
        $item[$Field] = $item[$Field] + $Mark
        $said = @(Get-SfTestReasonText (Invoke-SfTestProof $answers))
        $said.Count | Should -Be 1
        $said[0] | Should -BeLike $(if ($Field -ceq 'status') { 'refused: CI result: 1 of 2 * did not finish.' } else { 'refused: CI result: 1 of 2 * did not pass.' })
    }

    It 'says that a run did not finish when its status only looks like completed, whatever its conclusion is' {
        foreach ($list in 'runs', 'workflowRuns') {
            $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
            $run = @($proof.ciResult[$list])[0]
            $run.status = "completed$([char]0x200B)"
            $run.conclusion = 'failure'
            $said = @(Get-SfTestReasonText $proof)
            $said.Count | Should -Be 1 -Because $list
            $said[0] | Should -BeLike 'refused: CI result: 1 of 2 * did not finish.' -Because $list
        }
    }

    It 'does not read a job as CI result when its name has <Name> in it' -ForEach $script:hidden {
        $answers = New-SfTestPassingAnswers
        foreach ($key in 'headJobsPull', 'headJobsPush') {
            foreach ($job in $answers[$script:keys[$key]][0].jobs) { if ($job.name -ceq 'CI result') { $job.name = "CI$Mark result" } }
        }
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs).Count | Should -Be 0
        Get-SfTestReasonText $proof | Should -BeExactly @("refused: $script:refusedRun")
    }

    It 'is Not known when a job names a commit with <Name> in it' -ForEach $script:hidden {
        $answers = New-SfTestPassingAnswers
        $job = $answers[$script:keys.headJobsPull][0].jobs[0]
        $job.head_sha = $job.head_sha + $Mark
        $proof = Invoke-SfTestProof $answers
        $proof.ciResult | Should -BeNullOrEmpty
        @(Get-SfTestReasonText $proof | Where-Object { $_ -clike 'notKnown: CI result: *' }).Count | Should -Be 1
    }

    It 'does not take a base branch with <Name> in its name as the default branch' -ForEach $script:hidden {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.pull].base.ref = "main$Mark"
        $proof = Invoke-SfTestProof $answers
        $proof.mainHeadCommit | Should -BeNullOrEmpty
        (Invoke-SfTestGuardOn $proof).decision | Should -BeExactly 'refuse'
    }
}
