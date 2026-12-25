#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-CALLED-FILES-1: the reusable workflows and the actions of the
# repository that the CI workflow calls (design section 5, Merging, The files
# that the CI workflow calls). A builder's branch writes these files, so each
# case that hides a call or a continue-on-error is an attack: the guard must
# refuse it, or say Not known.
#
# Most cases ask the WHOLE guard: recorded answers of GitHub, the boundary,
# the proof, its schema and the decision. Only the CI workflow and the files
# that it calls are planted.
BeforeDiscovery {
    # Each value of uses, and what the guard says for a step that has it. Own
    # is the name of the target.
    $script:unclear = @(
        '${{ inputs.which }}', 'contoso/a@${{ inputs.ref }}', 'docker://${{inputs.image}}', './${{ inputs.which }}', '"$/${{ matrix.a }}"', '../a', './../a', './a/../b', '$/a/./b', './a//b', '$//', '/a', 'a', './a b', '".\\a"', '$a', '~/a',
        './a.', "'./a. '", './a@v1', '$/a@main', 'contoso/a', '../a@v1', './../a@v1', 'contoso/..@v1', '"./a\u200B"', '"./\u0430"', '""', '', '[ ./a ]', '{ a: ./a }', "|`n          ./a", ">-`n          ./a", 'docker://', "'$('./' + ('a' * 200))'"
    )
}
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_MergeProofAnswers.ps1')
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:soft = '      continue-on-error: true'
    $script:see = " See the section The files that the CI calls of the factory's docs/agent-guide.md."
    $script:lead = 'notKnown: CI result: Not known. The guard cannot follow each file that the CI workflow calls on the head commit. '

    function New-SfTestCi {
        <# A CI workflow with the jobs lint and tests and the factory's own CI result job. -Steps: lines of the steps of tests. -Job: all lines of the job tests. #>
        param([string[]]$Steps = @('      - run: ./test.sh'), [string[]]$Job)
        if (-not $Job) { $Job = @('    runs-on: ubuntu-latest', '    steps:') + $Steps }
        $text = (@('name: CI', 'on:', '  pull_request:', 'jobs:', '  lint:', '    runs-on: ubuntu-latest', '    steps:', '      - run: ./lint.sh', '  tests:') + $Job + '') -join "`n"
        InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Add-SfCiResultJob -Read (Read-SfWorkflowJobs -Text $t) }
    }
    function New-SfTestAction {
        <# A composite action. Each step is its lines, with the indent of a list item. #>
        param([string[]]$Steps = @('    - run: ./test.sh', '      shell: bash'))
        (@('name: Tests', 'runs:', '  using: composite', '  steps:') + $Steps + '') -join "`n"
    }
    function New-SfTestCalled {
        <# A reusable workflow with one job, unit. #>
        param([string[]]$Steps = @('      - run: ./test.sh'))
        (@('on:', '  workflow_call:', 'jobs:', '  unit:', '    runs-on: ubuntu-latest', '    steps:') + $Steps + '') -join "`n"
    }
    function Get-SfTestAnswers {
        <# Passing answers with this CI on main and on the head, and with files at the head commit only. #>
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{})
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.ciMain] = New-SfTestContent -Path $script:ciPath -Text $Ci
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text $Ci
        foreach ($name in $Files.Keys) { $answers["$script:repo/contents/${name}?ref=$script:head"] = New-SfTestContent -Path $name -Text $Files[$name] }
        # The folder of each file, as GitHub lists it.
        foreach ($group in @($Files.Keys | Group-Object { if ($_.Contains('/')) { $_.Substring(0, $_.LastIndexOf('/')) } else { '' } })) {
            $answers["$script:repo/contents/$($group.Name)?ref=$script:head"] = @($group.Group | Sort-Object | ForEach-Object { @{ type = 'file'; name = $_.Split('/')[-1]; path = $_ } })
        }
        $answers
    }
    function Get-SfTestGuardText {
        <# The whole answer of the guard on answers: "allow", or each reason as "outcome: text". No reason of another check is allowed. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $Answers)
        if ($decision.decision -ceq 'allow') { @($decision.reasons).Count | Should -Be 0; return 'allow' }
        @($decision.reasons | Where-Object check -NE 'ciResult').Count | Should -Be 0
        @($decision.reasons | ForEach-Object { "$($_.outcome): $($_.text)" }) -join ' | '
    }
    function Get-SfTestAnswer {
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{})
        Get-SfTestGuardText (Get-SfTestAnswers -Ci $Ci -Files $Files)
    }
    function Get-SfTestSoft {
        <# What the guard says for these places with continue-on-error. #>
        param([Parameter(Mandatory)][string]$Places)
        "refused: CI result: these places in files that the CI workflow calls on the head commit have continue-on-error: $Places. A test can fail there, and CI result still passes. Remove continue-on-error, or set it to false."
    }
    function Get-SfTestReads {
        <# The reads of the last proof at the head commit, but for the CI workflow itself. #>
        @($script:calls | Where-Object { $_.Key -like "*/contents/*?ref=$script:head" -and $_.Key -cne $script:keys.ciHead } | ForEach-Object { $_.Key.Substring("$script:repo/contents/".Length).Split('?')[0] })
    }
    function Get-SfTestWalk {
        <# Read-SfCalledFile on texts, with no GitHub: each problem as "why file job step called", then each soft place. #>
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{})
        InModuleScope SoftwareFactory -Parameters @{ ci = $Ci; files = $Files } {
            param($ci, $files)
            $target = @{ repository = 'contoso/factory-sandbox'; paths = @($files.Keys); files = $files }
            $said = Read-SfTargetCalledFile -Target $target -Path '.github/workflows/ci.yml' -Tree (Read-SfWorkflowText -Text $ci).Tree
            @($said.notKnown | ForEach-Object { "$($_.why) $($_.file) $($_.job) $($_.step) $($_.called)" }) + @($said.continueOnError | ForEach-Object { "soft $($_.file) $($_.job) $($_.step)" })
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the called files: an ordinary target' {

    It 'with no call to a file of its own, gets the same answer and takes no more reads' {
        Get-SfTestAnswer (New-SfTestCi) | Should -BeExactly 'allow'
        $script:calls.Count | Should -Be 20 -Because 'one merge proof is 20 reads (tests/unit/MergeProof.Tests.ps1)'
        Get-SfTestReads | Should -BeNullOrEmpty
        $proof = Invoke-SfTestProof (Get-SfTestAnswers -Ci (New-SfTestCi))
        ConvertTo-Json -InputObject $proof.ciCalledFiles -Compress -Depth 5 | Should -BeExactly '{"continueOnError":[],"notKnown":[]}'
    }

    It 'with actions of other repositories and a Docker image, takes no more reads: <_>' -ForEach @(
        'actions/checkout@v4', "'actions/setup-node@0123456789abcdef'", 'contoso/actions/sub/dir@main', 'docker://alpine:3.20', 'contoso-other/factory-sandbox@v1', 'contoso/other.git@v1', 'contoso/factory-sandbox.github@v1'
    ) {
        Get-SfTestAnswer (New-SfTestCi "      - uses: $_") | Should -BeExactly 'allow'
        $script:calls.Count | Should -Be 20
    }

    It 'reads one workflow text as a tree one time in one proof, when main and the head have the same text (SF-CI-READ-TIME-1)' {
        $script:realTree = InModuleScope SoftwareFactory { (Get-Command Read-SfWorkflowTree).ScriptBlock }
        $script:trees = 0
        Mock -ModuleName SoftwareFactory Read-SfWorkflowTree { $script:trees++; & $script:realTree -Read $Read }
        Get-SfTestAnswer (New-SfTestCi) | Should -BeExactly 'allow'
        $script:trees | Should -Be 1
        # Another text at the head is another tree: an answer is never of another text.
        $script:trees = 0
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi)
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text (New-SfTestCi '      - run: x', $script:soft.Replace('      c', '        c'))
        Get-SfTestGuardText $answers | Should -Match 'have continue-on-error: tests\.'
        $script:trees | Should -Be 2
    }

    It 'a CI workflow with calls that are clean gets an allow, and takes one read for a workflow and two for an action' {
        $ci = New-SfTestCi -Job '    uses: ./.github/workflows/tests.yml'
        $files = @{
            '.github/workflows/tests.yml'    = New-SfTestCalled '      - uses: $/.github/actions/unit'
            '.github/actions/unit/action.yml' = New-SfTestAction
        }
        Get-SfTestAnswer $ci $files | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Be @('.github/workflows/tests.yml', '.github/actions/unit', '.github/actions/unit/action.yml')
        $script:calls.Count | Should -Be 23
    }

    It 'a called workflow that is also on main takes no more reads than any workflow file on main' {
        $ci = New-SfTestCi -Job '    uses: $/.github/workflows/tests.yml'
        $answers = Get-SfTestAnswers -Ci $ci -Files @{ '.github/workflows/tests.yml' = (New-SfTestCalled) }
        $listed = @($answers[$script:keys.workflows])
        $more = ConvertFrom-Json (ConvertTo-Json -InputObject $listed[0] -Depth 5) -AsHashtable
        $more.path = '.github/workflows/tests.yml'; $more.name = 'tests.yml'
        $answers[$script:keys.workflows] = @($listed) + $more
        $answers["$script:repo/contents/.github/workflows/tests.yml?ref=$script:mainHead"] = New-SfTestContent -Path '.github/workflows/tests.yml' -Text (New-SfTestCalled)
        Get-SfTestGuardText $answers | Should -BeExactly 'allow'
        $script:calls.Count | Should -Be 22 -Because '20, and 2 for one workflow file more'
    }

    It 'reads a file that is called two times one time' {
        $ci = New-SfTestCi '      - uses: $/a', '      - uses: $/a/'
        Get-SfTestAnswer $ci @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Be @('a', 'a/action.yml')
    }
}

Describe 'the called files: continue-on-error in one is refused as in the CI workflow' {

    It 'in a reusable workflow, on a step or on the job, and the guard names the file and the job (<Where>)' -ForEach @(
        @{ Where = 'a step'; Find = '      - run: ./test.sh'; Put = "      - run: ./test.sh`n        continue-on-error: true" }
        @{ Where = 'the job'; Find = '    runs-on: ubuntu-latest'; Put = "    runs-on: ubuntu-latest`n    continue-on-error: true" }
    ) {
        $text = (New-SfTestCalled).Replace($Find, $Put)
        $text | Should -Match 'continue-on-error'
        foreach ($from in './', '$/') {
            Get-SfTestAnswer (New-SfTestCi -Job "    uses: $from.github/workflows/tests.yaml") @{ '.github/workflows/tests.yaml' = $text } | Should -BeExactly (Get-SfTestSoft 'the job unit of .github/workflows/tests.yaml')
        }
    }

    It 'in an action, and the guard names the file and the step' {
        $action = New-SfTestAction '    - run: ./a.sh', '      shell: bash', '    - run: ./test.sh', '      shell: bash', $script:soft
        foreach ($uses in '$/tools/unit', '"$/tools\u002Funit"', "'$/tools/unit/'") {
            Get-SfTestAnswer (New-SfTestCi "      - uses: $uses") @{ 'tools/unit/action.yaml' = $action } | Should -BeExactly (Get-SfTestSoft 'step 2 of tools/unit/action.yaml') -Because $uses
        }
    }

    It 'in the action of the root folder' {
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/') @{ 'action.yml' = (New-SfTestAction '    - run: ./test.sh', $script:soft) } | Should -BeExactly (Get-SfTestSoft 'step 1 of action.yml')
    }

    It 'three files deep: a workflow, an action, and an action that it uses' {
        $files = @{
            '.github/workflows/t.yml' = New-SfTestCalled '      - uses: $/a'
            'a/action.yml'            = New-SfTestAction '    - uses: $/b'
            'b/action.yml'            = New-SfTestAction '    - run: ./test.sh', $script:soft
        }
        Get-SfTestAnswer (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') $files | Should -BeExactly (Get-SfTestSoft 'step 1 of b/action.yml')
    }

    It 'every value but the plain word false refuses in an action too: <_>' -ForEach @('true', '${{ inputs.soft }}', "'false'", '') {
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = (New-SfTestAction '    - run: x', "      continue-on-error: $_") } | Should -BeExactly 'soft a/action.yml  1'
    }

    It 'the plain word false passes, and so does the name where the writer chooses the names' {
        $action = (New-SfTestAction '    - run: x', '      continue-on-error: false', '      env:', '        continue-on-error: true', '        uses: ./gone').Replace('runs:', "inputs:`n  continue-on-error:`n    description: a name`nruns:")
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = $action } | Should -BeExactly 'allow'
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = "name: A`nruns:`n  using: docker`n  image: Dockerfile`n  env:`n    continue-on-error: 'true'`n" } | Should -BeNullOrEmpty
    }

    It 'the key counts outside the list of steps too: <Case>' -ForEach @(
        @{ Case = 'in runs itself'; Runs = "  steps:`n    - run: x`n  continue-on-error: true"; Want = 'soft a/action.yml  ' }
        @{ Case = 'steps that are no list'; Runs = "  steps:`n    one:`n      continue-on-error: true"; Want = 'soft a/action.yml  ' }
        @{ Case = 'a second spelling of steps'; Runs = "  Steps:`n    - run: x`n      continue-on-error: true"; Want = 'soft a/action.yml  ' }
        @{ Case = 'a step through an alias'; Runs = "  env:`n    A: &s`n      run: x`n      continue-on-error: true`n  steps:`n    - *s"; Want = 'soft a/action.yml  1' }
    ) {
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = "name: A`nruns:`n  using: composite`n$Runs`n" } | Should -BeExactly $Want
    }

    It 'names the first places in a fixed length, and counts the others' {
        $steps = @(foreach ($i in 1..50) { "    - run: s$i"; $script:soft })
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = (New-SfTestAction $steps) } | Should -BeExactly (Get-SfTestSoft "$(@(foreach ($i in 1..7) { "step $i of a/action.yml" }) -join ', ') and 43 more")
    }

    It 'gives both reasons when a place has it and another call is not known, and the reason of the CI workflow itself stays' {
        $ci = New-SfTestCi '      - uses: $/a', '      - uses: $/gone', '        continue-on-error: true'
        $said = Get-SfTestAnswer $ci @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $said | Should -BeExactly ('refused: CI result: these jobs of the CI workflow on the head commit have continue-on-error: tests. Such a job can pass when a test in it fails. Remove continue-on-error from each job and each step of the workflow. | ' + (Get-SfTestSoft 'step 1 of a/action.yml') + " | ${script:lead}The job tests of .github/workflows/ci.yml uses gone, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path.$script:see")
    }
}

Describe 'the called files: what nobody can follow is Not known' {

    It 'a uses that is not clear: <_>' -ForEach $script:unclear {
        $said = Get-SfTestAnswer (New-SfTestCi "      - uses: $_") @{ 'a/action.yml' = (New-SfTestAction); 'action.yml' = (New-SfTestAction) }
        $said | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml has a uses that the factory cannot follow. Write it in one of the forms of the section The files that the CI calls.$script:see"
        Get-SfTestReads | Should -BeNullOrEmpty
    }

    It 'a job that calls something other than a file in .github/workflows: <_>' -ForEach @('./a', '$/a/t.yml', './.github/workflows/sub/t.yml', './.github/workflows/t.txt', './.github/workflows/t.yml/', './.github/workflows/t.yml@main', '${{ inputs.w }}') {
        Get-SfTestWalk (New-SfTestCi -Job "    uses: $_") @{ '.github/workflows/t.yml' = (New-SfTestCalled) } | Should -BeExactly 'usesNotClear .github/workflows/ci.yml tests  '
    }

    It 'a uses that an alias, an escape or another case could hide is followed: <Case>' -ForEach @(
        @{ Case = 'an alias of the value'; Steps = @('      - run: x', '        env:', '          A: &u $/a', '      - uses: *u') }
        @{ Case = 'an alias of the step'; Steps = @('      - run: x', '        env:', '          A: &s', '            uses: $/a', '      - *s') }
        @{ Case = 'an escape in the value'; Steps = @('      - uses: "\x24/a"') }
        @{ Case = 'braces on one line'; Steps = @('      - { "uses": "$/a" }') }
        @{ Case = 'another case of the key'; Steps = @('      - Uses: $/a') }
        @{ Case = 'a parallel group'; Steps = @('      - parallel:', '          - uses: $/a') }
    ) {
        $said = Get-SfTestWalk (New-SfTestCi $Steps) @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        # What GitHub makes of a step in a group is the guard's not known, never a pass.
        $said | Should -Not -BeNullOrEmpty
        $said | Should -BeIn @('soft a/action.yml  1', 'usesNotClear .github/workflows/ci.yml tests  ')
    }

    It 'a uses under a merge key is not clear' {
        Get-SfTestWalk (New-SfTestCi '      - run: x', '        env:', '          A: &s', '            uses: $/a', '      - <<: *s') @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeExactly 'usesNotClear .github/workflows/ci.yml tests  '
    }

    It 'this repository by its name, in any case: <_>' -ForEach @(
        'contoso/factory-sandbox/a@main', 'Contoso/Factory-Sandbox@v1'
        # GitHub takes a clone URL with .git and without it: the name can mean the same repository.
        'contoso/factory-sandbox.git/a@main', 'Contoso/Factory-Sandbox.GIT@v1', 'contoso/factory-sandbox.git.git@v1'
    ) {
        Get-SfTestAnswer (New-SfTestCi "      - uses: $_") @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml names this repository in its uses. Write `$/ and the path in the repository, with no @.$script:see"
        Get-SfTestReads | Should -BeNullOrEmpty
    }

    It 'a file that is not there: <Case>' -ForEach @(
        @{ Case = 'no folder'; Files = @{} }
        @{ Case = 'a folder with no action file'; Files = @{ 'a/run.sh' = 'x' } }
        @{ Case = 'the name in another case'; Files = @{ 'a/Action.yml' = 'x' } }
    ) {
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $Files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path.$script:see"
    }

    It 'a workflow that is not there' {
        Get-SfTestAnswer (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses .github/workflows/t.yml, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path.$script:see"
    }

    It 'a folder with two action files: <_>' -ForEach @('action.yaml', 'Action.yml') {
        # A hashtable literal does not see the case of a name.
        $files = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($name in 'action.yml', $_) { $files["a/$name"] = New-SfTestAction }
        $files.Count | Should -Be 2
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a, and that folder has more than one action file. Keep one, with the name action.yml.$script:see"
    }

    It 'a file that GitHub did not give, and then no more reads: <Case>' -ForEach @(
        @{ Case = 'the folder'; Key = 'a'; Value = @{ __status = 500 } }
        @{ Case = 'the file'; Key = 'a/action.yml'; Value = @{ __status = 500 } }
        @{ Case = 'a file with no text'; Key = 'a/action.yml'; Value = @{ type = 'submodule'; path = 'a/action.yml' } }
        @{ Case = 'a folder that is not whole'; Key = 'a'; Value = @(@{ type = 'file'; path = 'a/action.yml' }) + @(foreach ($i in 2..1000) { @{ type = 'file'; path = "a/$i" } }) }
        @{ Case = 'an entry with no path'; Key = 'a'; Value = @(@{ type = 'file' }) }
    ) {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a', '      - uses: $/b') -Files @{ 'a/action.yml' = (New-SfTestAction); 'b/action.yml' = (New-SfTestAction) }
        $answers["$script:repo/contents/${Key}?ref=$script:head"] = $Value
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a, and GitHub did not give that file. Make sure that it is a text file, and then try again.$script:see"
        Get-SfTestReads | Should -Not -Contain 'b'
    }

    It 'a file that is not in the forms of the reader: <Case>' -ForEach @(
        @{ Case = 'a tag'; Text = "name: !!str A`nruns:`n  steps: []`n" }
        @{ Case = 'no runs'; Text = "name: A`n" }
        @{ Case = 'runs that is a text'; Text = "name: A`nruns: composite`n" }
        @{ Case = 'two spellings of runs'; Text = "runs:`n  steps:`n    - run: x`nRuns:`n  steps:`n    - run: x`n      continue-on-error: true`n" }
        @{ Case = 'two spellings of steps'; Text = "runs:`n  steps:`n    - run: x`n  Steps:`n    - run: y`n" }
        @{ Case = 'an escape in a key'; Text = "runs:`n  steps:`n    - run: x`n      `"continue\x2don-error`": true`n" }
        @{ Case = 'a long line'; Text = "runs:`n  steps:`n    - run: $('a' * 20001)`n" }
        @{ Case = 'an empty file'; Text = '' }
    ) {
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = $Text } | Should -BeExactly "${script:lead}The file a/action.yml is not in the forms that the factory reads. Correct that file.$script:see"
    }

    It 'a called workflow that is not in the forms of the reader' {
        Get-SfTestWalk (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') @{ '.github/workflows/t.yml' = "on: workflow_call`n" } | Should -BeExactly 'notClear .github/workflows/t.yml   '
    }

    It 'a file that calls itself, directly or through others: <Case>' -ForEach @(
        @{ Case = 'directly'; A = '$/a'; B = '$/a' }
        @{ Case = 'through another'; A = '$/b'; B = '$/a' }
    ) {
        $files = @{ 'a/action.yml' = (New-SfTestAction "    - uses: $A"); 'b/action.yml' = (New-SfTestAction "    - uses: $B") }
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $files | Should -BeExactly "${script:lead}The file a/action.yml calls itself, directly or through another file. Remove that call.$script:see"
    }

    It 'a workflow that calls the CI workflow' {
        Get-SfTestWalk (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') @{ '.github/workflows/t.yml' = (New-SfTestCalled).Replace("    runs-on: ubuntu-latest`n    steps:`n      - run: ./test.sh", '    uses: ./.github/workflows/ci.yml') } | Should -BeExactly 'cycle .github/workflows/ci.yml   '
    }

    It 'names the first problems in a fixed length, and counts the others' {
        $said = Get-SfTestAnswer (New-SfTestCi '      - uses: $/a', '      - uses: $/b', '      - uses: $/c', '      - uses: $/d')
        $one = { param($name) "The job tests of .github/workflows/ci.yml uses $name, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path." }
        $said | Should -BeExactly "${script:lead}$(& $one 'a') Other problems: 3.$script:see"
    }
}

Describe 'the called files: the fixed limits' {

    It 'follows 20 files, and says Not known at one more, before it reads it' {
        $steps = @(foreach ($i in 1..20) { "      - uses: `$/a$i" })
        $files = @{}; foreach ($i in 1..21) { $files["a$i/action.yml"] = New-SfTestAction }
        Get-SfTestAnswer (New-SfTestCi $steps) $files | Should -BeExactly 'allow'
        @(Get-SfTestReads).Count | Should -Be 40
        Get-SfTestAnswer (New-SfTestCi ($steps + '      - uses: $/a21')) $files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a21, and the factory stopped there. It follows at most 20 files, 10 levels and 200000 characters. Call fewer or smaller files.$script:see"
        @(Get-SfTestReads).Count | Should -Be 40
    }

    It 'follows 10 levels, and says Not known at one more' {
        $files = @{}; foreach ($i in 1..10) { $files["a$i/action.yml"] = New-SfTestAction "    - uses: `$/a$($i + 1)" }
        $files['a11/action.yml'] = New-SfTestAction
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a2') $files | Should -BeNullOrEmpty
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a1') $files | Should -BeExactly 'limit a10/action.yml  1 a11'
    }

    It 'follows 200000 characters in all files together, and says Not known past that' {
        $big = { param($length) $text = New-SfTestAction; $lines = [System.Text.StringBuilder]::new($text); while ($lines.Length -lt $length - 1000) { $null = $lines.Append('#').Append('x' * 900).Append("`n") }; $null = $lines.Append('#').Append('x' * ($length - $lines.Length)); $lines.ToString() }
        $files = @{ 'a/action.yml' = (& $big 100000); 'b/action.yml' = (& $big 100000) }
        $files['b/action.yml'].Length | Should -Be 100000
        $ci = New-SfTestCi '      - uses: $/a', '      - uses: $/b'
        Get-SfTestWalk $ci $files | Should -BeNullOrEmpty
        $files['b/action.yml'] += 'x'
        Get-SfTestWalk $ci $files | Should -BeExactly 'limit .github/workflows/ci.yml tests  b'
    }

    It 'reads 100000 nodes in all called files together' {
        # Each file alone is under the limit: the two together are not.
        $many = "runs:`n  env:`n    A: &a [$(@(1..600 | ForEach-Object { 'c' }) -join ', ')]`n  steps:`n$(@(1..100 | ForEach-Object { "    - { x$($_): { a: *a } }" }) -join "`n")`n"
        $alone = Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = $many }
        $alone | Should -BeNullOrEmpty
        $both = Get-SfTestWalk (New-SfTestCi '      - uses: $/a', '      - uses: $/b') @{ 'a/action.yml' = $many; 'b/action.yml' = $many }
        $both | Should -BeExactly 'notClear b/action.yml   '
    }

    It 'starts no read after 30 seconds, gives the wait of a retry the same end, and puts the old end back' {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a', '      - uses: $/b') -Files @{ 'a/action.yml' = (New-SfTestAction); 'b/action.yml' = (New-SfTestAction) }
        $script:start = [DateTimeOffset]::new(2026, 12, 24, 0, 0, 0, [timespan]::Zero)
        $script:asked = 0
        # The first question sets the end. a starts at 29 seconds, b at 30.
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:asked++; $script:start.AddSeconds(@(0, 29, 30)[[Math]::Min($script:asked, 3) - 1]) }
        $script:ends = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName SoftwareFactory Set-SfGitHubDeadline { $script:ends.Add($Until) }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The factory stopped at the job tests of .github/workflows/ci.yml, because the work on the called files took more than 30 seconds. Call fewer files, and then try again.$script:see"
        Get-SfTestReads | Should -Be @('a', 'a/action.yml')
        $script:ends.Count | Should -Be 2
        $script:ends[0] | Should -Be $script:start.AddSeconds(30)
        $script:ends[1] | Should -BeNullOrEmpty
    }

    It 'stops after 30 seconds also when no read is left to make: <Case>' -ForEach @(
        @{ Case = 'the same file again'; Again = '$/a' }, @{ Case = 'a uses that is not clear'; Again = '../a' }, @{ Case = 'another repository'; Again = 'contoso/x@v1' }
    ) {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a', "      - uses: $Again") -Files @{ 'a/action.yml' = (New-SfTestAction) }
        $script:start = [DateTimeOffset]::new(2026, 12, 24, 0, 0, 0, [timespan]::Zero)
        $script:asked = 0
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:asked++; $script:start.AddSeconds(@(0, 29, 30)[[Math]::Min($script:asked, 3) - 1]) }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The factory stopped at the job tests of .github/workflows/ci.yml, because the work on the called files took more than 30 seconds. Call fewer files, and then try again.$script:see"
    }

    It 'the bootstrap holds no lock, so it has no time limit' {
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { [DateTimeOffset]::MaxValue }
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeNullOrEmpty
    }

    It 'keeps each call of a file one time, so many calls of one file do not walk it again' {
        $files = @{ 'a/action.yml' = (New-SfTestAction @(foreach ($i in 1..50) { '    - uses: $/b' })); 'b/action.yml' = (New-SfTestAction) }
        Mock -ModuleName SoftwareFactory Get-SfCalledFileReach { $script:from.Add($From.Count); foreach ($one in $Files) { $script:from.Add($one.Calls.Count) } }
        $script:from = [System.Collections.Generic.List[int]]::new()
        Get-SfTestWalk (New-SfTestCi @(foreach ($i in 1..50) { '      - uses: $/a' })) $files | Should -BeNullOrEmpty
        ($script:from | Measure-Object -Maximum).Maximum | Should -Be 1
        # One question for each file, and not one for each job.
        Should -Invoke -ModuleName SoftwareFactory Get-SfCalledFileReach -Times 3 -Exactly
    }

    It 'keeps an earlier end that the caller set, and puts it back' {
        $end = InModuleScope SoftwareFactory {
            $early = (Get-SfGitHubClock).AddSeconds(5)
            Set-SfGitHubDeadline -Until $early
            try {
                Mock Read-SfCalledFile { $script:during = Get-SfGitHubDeadline }
                $null = Read-SfMergeProofCalledFile -Repository 'contoso/x' -Ref 'main' -Path 'ci.yml' -Tree ([pscustomobject]@{}) -HeadWorkflowFiles @()
                @($script:during -eq $early), @((Get-SfGitHubDeadline) -eq $early)
            }
            finally { Set-SfGitHubDeadline -Until $null }
        }
        $end | Should -Be @($true, $true)
    }
}

Describe 'the called files: an action with ./ is always Not known' {
    # GitHub reads it from the checked-out files, and any step before it can
    # change them. The guard reads the commit, so it would read another file.

    It 'in a step of the CI workflow, with no read of the action: <_>' -ForEach @('./a', "'./a/'", './', '"\x2e/a"') {
        $files = @{ 'a/action.yml' = (New-SfTestAction); 'action.yml' = (New-SfTestAction) }
        Get-SfTestAnswer (New-SfTestCi "      - uses: $_") $files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses an action with ./, which GitHub reads from files that a step before it can change. Write `$/ in place of ./ before the path of the action.$script:see"
        Get-SfTestReads | Should -BeNullOrEmpty
    }

    It 'the way out of the sentence passes: $/ with the same path' {
        Get-SfTestAnswer (New-SfTestCi '      - { uses: actions/checkout@v4, with: { ref: main, path: a } }', '      - uses: $/a') @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeExactly 'allow'
    }

    It 'in an action that the CI uses, and in a job of a called workflow, and it names that place' {
        Get-SfTestWalk (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = (New-SfTestAction '    - uses: ./b'); 'b/action.yml' = (New-SfTestAction) } | Should -BeExactly 'dotAction a/action.yml  1 '
        Get-SfTestWalk (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') @{ '.github/workflows/t.yml' = (New-SfTestCalled '      - uses: ./a'); 'a/action.yml' = (New-SfTestAction) } | Should -BeExactly 'dotAction .github/workflows/t.yml unit  '
    }
}

Describe 'the called files: the proof field and the reasons' {

    It 'is null when the CI result job was not found, and gives one reason and not two' {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi)
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text "on: push`njobs:`n  a:`n    runs-on: x`n"
        $proof = Invoke-SfTestProof $answers
        $proof.Contains('ciCalledFiles') | Should -BeTrue
        $proof.ciCalledFiles | Should -BeNullOrEmpty
        Get-SfTestGuardText $answers | Should -BeExactly "refused: CI result: the CI workflow on the head commit has no CI result job. Copy the job from the section The CI result job of the factory's docs/agent-guide.md."
    }

    It 'an answer about another workflow is no answer' {
        Mock -ModuleName SoftwareFactory Read-SfCalledFile { [ordered]@{ path = '.github/workflows/other.yml'; continueOnError = @(); notKnown = @() } }
        Get-SfTestAnswer (New-SfTestCi) | Should -BeExactly 'notKnown: CI result: Not known. The guard could not read the files that the CI workflow calls on the head commit. Use only letters, digits, ., _, - and / in the names of the called files and their jobs, and then try again.'
    }

    It 'the files are read at the head commit, and never on main' {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a') -Files @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $answers["$script:repo/contents/a/action.yml?ref=$script:mainHead"] = New-SfTestContent -Path 'a/action.yml' -Text (New-SfTestAction)
        Get-SfTestGuardText $answers | Should -BeExactly (Get-SfTestSoft 'step 1 of a/action.yml')
        @($script:calls | Where-Object { $_.Key -like '*/contents/a*' -and $_.Key -notlike "*ref=$script:head" }).Count | Should -Be 0
    }

    It 'follows the CI workflow of the head, and not the one of main' {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi) -Files @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text (New-SfTestCi '      - uses: $/a')
        Get-SfTestGuardText $answers | Should -BeExactly (Get-SfTestSoft 'step 1 of a/action.yml')
    }

    It 'a value that this version does not write is Not known, and its text is in no sentence: <Case>' -ForEach @(
        @{ Case = 'null'; Value = $null }
        @{ Case = 'a list'; Value = @() }
        @{ Case = 'no list of places'; Value = @{ notKnown = @() } }
        @{ Case = 'no list of problems'; Value = @{ continueOnError = @() } }
        @{ Case = 'a place that is a text'; Value = @{ continueOnError = @('<b>'); notKnown = @() } }
        @{ Case = 'a file with another character'; Value = @{ continueOnError = @(@{ file = 'a/<b>.yml'; job = $null; step = 1 }); notKnown = @() } }
        @{ Case = 'one good place and one bad'; Value = @{ continueOnError = @(@{ file = 'a.yml'; job = $null; step = 1 }, @{ file = '<b>'; job = $null; step = 1 }); notKnown = @() } }
        @{ Case = 'a job with another character'; Value = @{ continueOnError = @(@{ file = 'a.yml'; job = '<b>'; step = $null }); notKnown = @() } }
        @{ Case = 'a step that is a text'; Value = @{ continueOnError = @(@{ file = 'a.yml'; job = $null; step = '<b>' }); notKnown = @() } }
        @{ Case = 'step 0'; Value = @{ continueOnError = @(@{ file = 'a.yml'; job = $null; step = 0 }); notKnown = @() } }
        @{ Case = 'a reason with no name'; Value = @{ continueOnError = @(); notKnown = @(@{ why = '<b>'; file = 'a.yml'; job = $null; step = 1; called = 'a' }) } }
        @{ Case = 'a called file with another character'; Value = @{ continueOnError = @(); notKnown = @(@{ why = 'notThere'; file = 'a.yml'; job = $null; step = 1; called = '<b>' }) } }
    ) {
        $proof = Invoke-SfTestProof (Get-SfTestAnswers -Ci (New-SfTestCi))
        $proof.ciCalledFiles = $Value
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons).Count | Should -Be 1
        $decision.reasons[0].outcome | Should -BeExactly 'notKnown'
        $decision.reasons[0].text | Should -BeExactly 'CI result: Not known. The guard could not read the files that the CI workflow calls on the head commit. Use only letters, digits, ., _, - and / in the names of the called files and their jobs, and then try again.'
    }

    It 'has one sentence for each code of the schema, none for another code, and each needs the owner' {
        $schema = ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable
        $codes = @($schema.properties.ciCalledFiles.oneOf[0].properties.notKnown.items.properties.why.enum)
        $codes.Count | Should -Be 10
        InModuleScope SoftwareFactory -Parameters @{ codes = $codes } {
            param($codes)
            $entry = { param($why) [ordered]@{ why = $why; file = 'a.yml'; job = 'j'; step = $null; called = 'b' } }
            $texts = @($codes | ForEach-Object { Get-SfCalledFileProblemText -Entry (& $entry $_) })
            @($texts | Where-Object { $_ } | Sort-Object -Unique).Count | Should -Be 10
            # The last sentence tells the owner what to do.
            foreach ($text in $texts) { $text | Should -Match '(?:^|\. )(?:Write|Correct|Remove|Add|Keep|Make sure|Call) [^.]*(?:\.yml|\./|[^.])*\.$'; $text | Should -Not -Match 'did not finish\.' }
            foreach ($bad in 'other', 'Cycle', "cycle$([char]0x200B)", '', $null, 1) { Get-SfCalledFileProblemText -Entry (& $entry $bad) | Should -BeNullOrEmpty }
            # Each code that the code writes is a code of the schema.
            $written = foreach ($name in 'Read-SfCalledFile', 'Find-SfCalledFilePath', 'Get-SfTargetCalledText', 'Read-SfMergeProofCalledText') {
                [regex]::Matches((Get-Command $name).Definition, "(?:problem |State = (?:\`$\(if \(\S+ -match '[^']+'\) \{ )?)'(\w+)'") | ForEach-Object { $_.Groups[1].Value }
            }
            @($written | Where-Object { $_ -cnotin @($codes) + 'read', 'found' }) | Should -BeNullOrEmpty
        }
    }
}

Describe 'the called files: a long reason does not hide the other reasons of the guard' {
    # The status comment keeps only WHOLE reasons within 1000 characters
    # (Get-SfGuardRefusalWords; found by the independent review). A branch
    # chooses the names, and each case has the longest ones that go into a
    # sentence.
    BeforeAll {
        $script:whys = @((ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable).properties.ciCalledFiles.oneOf[0].properties.notKnown.items.properties.why.enum)
        function Get-SfTestLongName {
            <# A name of exactly -Length characters that starts and ends with something to know it by. #>
            param([string]$Start, [int]$Length, [string]$End)
            $Start + ('x' * ($Length - $Start.Length - $End.Length)) + $End
        }
        $script:longFile = Get-SfTestLongName '.github/' 220 '/action.yml'
        $script:longJob = Get-SfTestLongName 'job_' 100 '_end'
        $script:longCalled = Get-SfTestLongName 'tools/' 220 '/called'
        function New-SfTestLongEntry {
            param([string]$Why, [int]$Count = 1)
            foreach ($i in 1..$Count) {
                $entry = [ordered]@{ file = $script:longFile; job = $script:longJob; step = $null }
                if ($Why) { $entry['why'] = $Why; $entry['called'] = if ($Why -cin 'notThere', 'twoFiles', 'notRead', 'limit') { $script:longCalled } else { $null } }
                $entry
            }
        }
        function Get-SfTestOwnerWords {
            <# What the owner reads: the whole guard on this field, with the factory paused as one more reason, through the real words of the status comment. #>
            param([object[]]$Soft = @(), [object[]]$NotKnown = @())
            $proof = Invoke-SfTestProof (Get-SfTestAnswers -Ci (New-SfTestCi))
            $proof.ciCalledFiles = [ordered]@{ continueOnError = $Soft; notKnown = $NotKnown }
            $proof.factoryPaused = $true
            Test-Json -Json (ConvertTo-Json -InputObject $proof -Depth 30) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeTrue
            $reasons = @((Invoke-SfTestGuardOn $proof).reasons | ForEach-Object { @{ check = $_.check; outcome = $_.outcome; text = $_.text } })
            $reasons.Count | Should -Be (1 + [int][bool]$Soft.Count + [int][bool]$NotKnown.Count)
            InModuleScope SoftwareFactory -Parameters @{ reasons = $reasons } { param($reasons) Get-SfGuardRefusalWords -Reasons $reasons }
        }
    }

    It 'the longest names for each code, one time and 200 times, beside continue-on-error and a third reason: the owner reads all three' {
        $script:whys.Count | Should -Be 10
        foreach ($why in $script:whys) {
            foreach ($count in 1, 200) {
                $words = Get-SfTestOwnerWords -Soft @(New-SfTestLongEntry -Count $count) -NotKnown @(New-SfTestLongEntry -Why $why -Count $count)
                $words.Length | Should -BeLessOrEqual 1000 -Because $why
                $words | Should -Not -Match 'The guard gave' -Because $why
                $words.EndsWith('The factory is paused.') | Should -BeTrue -Because $words
                $words.Contains($script:see) | Should -BeTrue -Because $words
                $words.Contains('Remove continue-on-error, or set it to false.') | Should -BeTrue -Because $words
                $words.Contains(' Other problems: 199.') | Should -Be ($count -eq 200) -Because $words
                $words.Contains(' and 199 more.') | Should -Be ($count -eq 200) -Because $words
                # A long name loses its middle, and keeps both ends.
                $words | Should -Match 'the job job_x+\.\.\.x+_end of \.github/x+\.\.\.x+/action\.yml'
                if ($why -cin 'notThere', 'twoFiles', 'notRead', 'limit') { $words | Should -Match 'uses tools/x+\.\.\.x+/called,' }
            }
        }
    }

    It 'lists that fill their limits to the last characters leave room for a third reason too' {
        $soft = @(foreach ($i in 1..9) { [ordered]@{ file = 'a'; job = $null; step = $i } }) * 50
        $bad = @([ordered]@{ why = 'cycle'; file = 'a'; job = $null; step = $null; called = $null }) * 500
        $words = Get-SfTestOwnerWords -Soft $soft -NotKnown $bad
        $words | Should -BeLike '* and * more. A test can fail there*' -Because 'the list was cut'
        $words | Should -BeLike '* Other problems: *'
        $words.EndsWith('The factory is paused.') | Should -BeTrue -Because $words
        $words.Length | Should -BeGreaterThan 900
    }

    It 'a name of the longest form that fits is there in full, and one character more is cut to the same length' {
        InModuleScope SoftwareFactory {
            foreach ($max in 40, 60) {
                Get-SfShortName -Name ('a' * $max) -Length $max | Should -BeExactly ('a' * $max)
                $short = Get-SfShortName -Name ('a' * $max + 'b') -Length $max
                $short.Length | Should -Be $max
                $short | Should -Match '^a+\.\.\.a+b$'
            }
        }
    }

    It 'Your actions and the readiness check give the names in full: they have no such limit' {
        InModuleScope SoftwareFactory -Parameters @{ soft = (New-SfTestLongEntry); bad = (New-SfTestLongEntry -Why 'notThere') } {
            param($soft, $bad)
            Get-SfCalledFileSentence -Called ([pscustomobject]@{ path = 'ci.yml'; continueOnError = @($soft); notKnown = @($bad) })
        } | Should -BeLike "*the job $script:longJob of $script:longFile. *The job $script:longJob of $script:longFile uses $script:longCalled, *"
    }
}

Describe 'the called files: the owner learns it before the first merge' {
    BeforeAll {
        function Get-SfTestCiPlan {
            <# The bootstrap's plan for the CI of a target, from the files it has. #>
            param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{})
            $all = @{ '.github/workflows/ci.yml' = $Ci }
            foreach ($name in $Files.Keys) { $all[$name] = $Files[$name] }
            InModuleScope SoftwareFactory -Parameters @{ all = $all } { param($all) Get-SfCiPlan -Target @{ repository = 'contoso/factory-sandbox'; defaultBranch = 'main'; paths = @($all.Keys); files = $all } }
        }
        function Get-SfTestBare {
            <# The same CI with no CI result job. #>
            param([Parameter(Mandatory)][string]$Ci)
            $Ci.Substring(0, $Ci.IndexOf("`n  ci-result:", [System.StringComparison]::Ordinal) + 1)
        }
    }

    It 'the plan names continue-on-error in a called file, and is complete without it' {
        $ci = New-SfTestCi '      - uses: $/a'
        (Get-SfTestCiPlan $ci @{ 'a/action.yml' = (New-SfTestAction) }).State | Should -BeExactly 'present-complete'
        $plan = Get-SfTestCiPlan $ci @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $plan.State | Should -BeExactly 'present-incomplete'
        $plan.Sentence.Contains('These places in files that .github/workflows/ci.yml calls have continue-on-error: step 1 of a/action.yml. CI result can then pass when a test fails, and the guard refuses each merge. Remove continue-on-error, or set it to false.') | Should -BeTrue -Because $plan.Sentence
    }

    It 'the plan says Not known for a call that the guard cannot follow' {
        $plan = Get-SfTestCiPlan (New-SfTestCi '      - uses: $/a')
        $plan.State | Should -BeExactly 'present-not-known'
        $plan.Sentence.Contains('The job tests of .github/workflows/ci.yml uses a, and the repository does not have it') | Should -BeTrue -Because $plan.Sentence
        # A file that is there, and that nobody read.
        (Get-SfTestCiPlan (New-SfTestCi '      - uses: $/a') @{ 'a/action.yml' = $null }).Sentence.Contains('uses a, and GitHub did not give that file. Make sure that it is a text file, and then try again.') | Should -BeTrue
    }

    It 'the plan says what to do for a job whose name goes into no sentence' {
        $ci = (New-SfTestCi '      - uses: $/gone').Replace('tests', 't' * 101)
        (Get-SfTestCiPlan $ci).Sentence.Contains('has a name that the factory does not write. Use only letters, digits, ., _, - and / in the names of the called files and their jobs.') | Should -BeTrue
    }

    It 'when the bootstrap adds the job, Your actions names the called file' {
        $bare = Get-SfTestBare (New-SfTestCi '      - uses: $/a')
        $plan = Get-SfTestCiPlan $bare @{ 'a/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $plan.State | Should -BeExactly 'add'
        $plan.Action.Contains('step 1 of a/action.yml') | Should -BeTrue -Because $plan.Action
        (Get-SfTestCiPlan $bare @{ 'a/action.yml' = (New-SfTestAction) }).Action | Should -BeNullOrEmpty
    }

    It 'the read of the target takes the text of each called action, and no more: <Case>' -ForEach @(
        # With the job, only that workflow counts, also beside another one on pull requests.
        @{ Case = 'the CI has the job'; Bare = $false; On = 'pull_request' }
        @{ Case = 'the CI does not have it yet'; Bare = $true; On = 'push' }
    ) {
        $ci = New-SfTestCi '      - uses: $/a'
        if ($Bare) { $ci = Get-SfTestBare $ci }
        $script:asked = [System.Collections.Generic.List[string]]::new()
        $script:texts = @{ 'a/action.yml' = (New-SfTestAction '    - uses: $/b'); 'b/action.yaml' = (New-SfTestAction) }
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { $script:asked.Add("$Path@$Commit"); $script:texts[$Path] }
        $files = InModuleScope SoftwareFactory -Parameters @{ ci = $ci; on = $On } {
            param($ci, $on)
            $files = @{ '.github/workflows/ci.yml' = $ci; '.github/workflows/other.yml' = "on: $on`njobs:`n  z:`n    runs-on: x`n    steps:`n      - uses: `$/c`n" }
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/ci.yml', '.github/workflows/other.yml', 'a/action.yml', 'b/action.yaml', 'c/action.yml') -Files $files
            $files
        }
        $script:asked | Should -Be @('a/action.yml@abc', 'b/action.yaml@abc')
        $files['a/action.yml'] | Should -BeExactly $script:texts['a/action.yml']
    }

    It 'a file with no text is asked one time, also when two workflows call it, and stays not read' {
        $script:asked = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { $script:asked.Add($Path); $null }
        $files = InModuleScope SoftwareFactory {
            $text = "on: pull_request`njobs:`n  z:`n    runs-on: x`n    steps:`n      - uses: `$/a`n"
            $files = @{ '.github/workflows/one.yml' = $text; '.github/workflows/two.yml' = $text }
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/one.yml', '.github/workflows/two.yml', 'a/action.yml') -Files $files
            $files
        }
        $script:asked | Should -Be @('a/action.yml')
        $files.Contains('a/action.yml') | Should -BeTrue
    }

    It 'the text of a name in another case is not the text of the file' {
        InModuleScope SoftwareFactory { (Get-SfTargetCalledText -Kind action -Path 'a' -Source ([pscustomobject]@{ Paths = @('a/action.yml'); Files = @{ 'A/action.yml' = 'x' } })).State } | Should -BeExactly 'notRead'
    }

    It 'the read of a target whose CI calls no file of its own takes no read' {
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { throw 'no read is allowed' }
        $files = InModuleScope SoftwareFactory -Parameters @{ ci = (New-SfTestCi '      - uses: actions/checkout@v4') } {
            param($ci)
            $files = @{ '.github/workflows/ci.yml' = $ci }
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/ci.yml', 'a/action.yml') -Files $files
            $files
        }
        $files.Count | Should -Be 1
    }

    It 'Read-SfBootstrapTarget asks for the called files' {
        InModuleScope SoftwareFactory { (Get-Command Read-SfBootstrapTarget).ScriptBlock.Ast.Find({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Read-SfBootstrapCalledFile' }, $true) } | Should -Not -BeNullOrEmpty
    }
}

Describe 'the called files: the agent guide and the code say the same thing' {
    BeforeAll {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/agent-guide.md')).Replace("`r`n", "`n")
        $part = [regex]::Match($guide, '(?s)\n### The files that the CI calls\n\n(?<lead>.*?)\n\n(?<rules>(?:- [^\n]+\n)+)\n')
        $script:rules = @($part.Groups['rules'].Value.TrimEnd("`n") -split "`n" | ForEach-Object { $_.Substring(2) })
        # Each code, and the start of the line of the guide that says what to do.
        $script:lines = [ordered]@{
            usesNotClear   = 'Write each `uses` as a text in one of these forms'
            thisRepository = 'For a file of the target itself, write `$/`'
            dotAction      = 'Use `$/` for an action, and not `./`'
            notThere       = 'Make sure that each file is in the target'
            twoFiles       = 'Keep one action file in a folder'
            notClear       = 'Write each called file in the forms of the list above'
            cycle          = 'Do not let a file call itself'
            limit          = 'Keep the called files at 20 or less, at 10 levels or less, and at 200,000 characters or less together.'
            notRead        = 'If GitHub did not give a file, or the work took more than 30 seconds'
            tooSlow        = 'If GitHub did not give a file, or the work took more than 30 seconds'
        }
    }

    It 'has one line for each code, and no line for nothing' {
        $schema = ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable
        $codes = @($schema.properties.ciCalledFiles.oneOf[0].properties.notKnown.items.properties.why.enum)
        (@($script:lines.Keys) | Sort-Object) -join ' ' | Should -BeExactly (($codes | Sort-Object) -join ' ')
        foreach ($code in $script:lines.Keys) { @($script:rules | Where-Object { $_.StartsWith($script:lines[$code], [System.StringComparison]::Ordinal) }).Count | Should -Be 1 -Because $code }
        foreach ($rule in $script:rules) { @($script:lines.Values | Where-Object { $rule.StartsWith($_, [System.StringComparison]::Ordinal) }).Count | Should -BeGreaterThan 0 -Because $rule }
    }

    It 'has the limits of the code' {
        $limits = InModuleScope SoftwareFactory { Get-SfCalledFileLimit }
        "$($limits.Files) $($limits.Levels) $($limits.Characters) $($limits.Nodes) $($limits.Seconds)" | Should -BeExactly '20 10 200000 100000 30'
        $design = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md')) -replace '\s+', ' '
        $design.Contains('20 files, 10 levels, 200000 characters, 100000 nodes and 30 seconds. Past a limit the answer is Not known') | Should -BeTrue
    }

    It 'each form of the guide is one that the code follows: <Uses>' -ForEach @(
        @{ Uses = '$/a'; Form = '`$/<path>`' }, @{ Uses = 'contoso/x@v1'; Form = '`<owner>/<name>@<ref>`' }
        @{ Uses = 'contoso/x/a@v1'; Form = '`<owner>/<name>/<path>@<ref>`' }, @{ Uses = 'docker://alpine'; Form = '`docker://<image>`' }
    ) {
        $script:rules[0].Contains($Form) | Should -BeTrue
        Get-SfTestWalk (New-SfTestCi "      - uses: $Uses") @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeNullOrEmpty
    }
}
