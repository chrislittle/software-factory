#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-RESULT-STEP-1 and SF-CI-RESULT-READ-TREE-1: the CI result job at the
# head commit must be the factory's own, or the guard refuses the merge
# (design section 5, Merging).
#
# A builder's branch writes the whole workflow, so each case here is an
# attack: a text with which CI result can pass when a job it needs fails, or
# with which the factory reads another job than GitHub runs. Each case goes
# the real way: the text, the merge proof's field, its schema, the guard. The
# rest of the proof is one that the guard allows, so the only reason is the
# case's own.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    . (Join-Path $PSScriptRoot '_MergeProofAnswers.ps1')

    # The proof of the attack list, which the guard allows: so a case gives
    # the WHOLE answer of the guard, not only one check of it.
    $attacks = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/guard-attacks/attacks.json'))
    $script:passing = (ConvertFrom-Json -InputObject $attacks -AsHashtable).baseProof
    $script:template = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/ci-result-step.txt')).Replace("`r`n", "`n").TrimEnd("`n")

    function Get-SfTestScript {
        <# The factory's script, each line with an indent. #>
        param([int]$Indent = 10, [string]$Text = $script:template)
        @($Text -split "`n" | ForEach-Object { if ($_) { (' ' * $Indent) + $_ } else { '' } }) -join "`n"
    }
    # The CI of a target: two jobs, and the factory's own CI result job.
    $script:good = @(
        'name: CI', 'on:', '  pull_request:', 'jobs:'
        '  lint:', '    runs-on: ubuntu-latest', '    steps:', '      - run: ./lint.sh'
        '  tests:', '    runs-on: ubuntu-latest', '    steps:', '      - run: ./test.sh'
        '  ci-result:', '    name: CI result', '    needs: [lint, tests]', '    if: ${{ always() }}', '    runs-on: ubuntu-latest', '    timeout-minutes: 5'
        '    steps:', '      - name: Every job passed', '        shell: pwsh', '        env:', '          SF_NEEDS: ${{ toJSON(needs) }}', '        run: |'
        (Get-SfTestScript), ''
    ) -join "`n"

    function Edit-SfTestText {
        <# The good text with one part replaced. The part must be there one time. #>
        param([string]$Find, [string]$Put, [string]$Text = $script:good)
        ([regex]::Matches($Text, [regex]::Escape($Find))).Count | Should -Be 1 -Because "the planted text must apply: $Find"
        $Text.Replace($Find, $Put)
    }
    function Get-SfTestField {
        <# The merge proof's ciResultJob for one workflow text. #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        $field = InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfMergeProofCiResultJob -File @{ found = $true; text = $t } -Path '.github/workflows/ci.yml' }
        ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $field -Depth 10) -AsHashtable
    }
    function Get-SfTestAnswer {
        <# The guard's whole answer for one workflow text: "allow", or each reason as "outcome: text". #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        $proof = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $script:passing -Depth 30) -AsHashtable
        $proof.ciResultJob = Get-SfTestField $Text
        Test-Json -Json (ConvertTo-Json -InputObject $proof -Depth 30) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeTrue -Because 'the proof must match its schema'
        $decision = Invoke-SfTestGuardOn $proof
        if ($decision.decision -ceq 'allow') { @($decision.reasons).Count | Should -Be 0; return 'allow' }
        @($decision.reasons | Where-Object check -NE 'ciResult').Count | Should -Be 0
        @($decision.reasons | ForEach-Object { "$($_.outcome): $($_.text)" }) -join ' | '
    }
    $script:zero = [string][char]0x200B
    $script:want = @{
        step      = "The first step of the CI result job is not the check of this factory version. It can be the check of an older version. Copy the job from the section The CI result job of the factory's docs/agent-guide.md."
        laterStep = 'The CI result job has a step after the check that is not a plain run step. Remove that step, or keep only its name, run, shell and env.'
        jobKey    = 'The CI result job has a key that the factory does not accept. Keep only name, needs, if, runs-on, permissions, timeout-minutes and steps.'
        runsOn    = 'The CI result job does not run on ubuntu-latest. Set its runs-on to ubuntu-latest.'
        timeout   = 'The timeout-minutes of the CI result job is not a whole number from 1 to 999. Correct it.'
        env       = 'The CI workflow has env at its top level, so its variables reach the CI result job. Move each variable to the env of the jobs that use it.'
        defaults  = 'The CI workflow has defaults at its top level that are not only the shell of its run steps. Move them to the defaults of the jobs that use them.'
        topKey    = 'The CI workflow has a key at its top level that the factory does not accept. Keep only name, run-name, on, permissions, concurrency, cache-mode, defaults and jobs.'
    }
    $script:lead = 'refused: CI result: the CI result job on the head commit is not in the form that the guard accepts. '
    $script:unclear = 'notKnown: CI result: Not known. The text of the CI workflow on the head commit is not clear to the guard. Write it in plain YAML, with one job named CI result: its name on one line and not as a block text, each quoted value on one line, no tag, no tab, no alias in that job, and no key or job id two times.'
    $script:noAlways = 'refused: CI result: the if: of the CI result job on the head commit is not exactly always(), so GitHub can skip the job when a job it needs fails. Set the if of the CI result job to always().'
    $script:noJob = "refused: CI result: the CI workflow on the head commit has no CI result job. Copy the job from the section The CI result job of the factory's docs/agent-guide.md."
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the CI result job: the factory''s own job is accepted' {

    It 'accepts the job in the base text of this file' {
        Get-SfTestAnswer $script:good | Should -BeExactly 'allow'
    }

    It 'accepts the CI workflow of the factory, with its second step' {
        Get-SfTestAnswer ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot '.github/workflows/ci.yml'))) | Should -BeExactly 'allow'
    }

    It 'accepts the recorded sandbox workflow at the head and on main, whose variable is SB_NEEDS' {
        $answers = New-SfTestAnswers
        foreach ($key in $script:keys.ciHead, $script:keys.ciMain) {
            $text = ConvertTo-SfTestText $answers[$key]
            $text | Should -Match 'SB_NEEDS'
            Get-SfTestAnswer $text | Should -BeExactly 'allow' -Because $key
        }
    }

    It 'accepts what the bootstrap writes: the new workflow, and the job in a workflow with an indent of <Unit>' -ForEach @(@{ Unit = 2 }, @{ Unit = 4 }) {
        $new = InModuleScope SoftwareFactory { New-SfCiWorkflowText -DefaultBranch 'main' }
        Get-SfTestAnswer $new | Should -BeExactly 'allow'
        $u = ' ' * $Unit
        $old = "on: [pull_request]`njobs:`n${u}a:`n$u${u}runs-on: ubuntu-latest`n$u${u}steps:`n$u$u$u- run: ./a.sh`n"
        $added = InModuleScope SoftwareFactory -Parameters @{ t = $old } { param($t) Add-SfCiResultJob -Read (Read-SfWorkflowJobs -Text $t) }
        $added | Should -Match 'name: CI result'
        Get-SfTestAnswer $added | Should -BeExactly 'allow'
    }

    It 'gives the needs and the if that the line reader gave, on each real workflow, and allows each with its needs as lines at the column of the key' {
        $answers = New-SfTestAnswers
        $texts = @(
            [System.IO.File]::ReadAllText((Join-Path $script:repoRoot '.github/workflows/ci.yml')).Replace("`r`n", "`n")
            ConvertTo-SfTestText $answers[$script:keys.ciHead]
            ConvertTo-SfTestText $answers[$script:keys.ciMain]
            InModuleScope SoftwareFactory { New-SfCiWorkflowText -DefaultBranch 'main' }
        )
        foreach ($text in $texts) {
            $line = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) @((Read-SfWorkflowJobs -Text $t).Jobs | Where-Object { $_.Name -ceq 'CI result' })[0] }
            $tree = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) $tree = Read-SfWorkflowTree -Read (Read-SfWorkflowJobs -Text $t); (Get-SfCiResultJobNeed -Job (Find-SfCiResultJob -Tree $tree).Jobs[0].Value).Ids }
            @($line.Needs).Count | Should -BeGreaterThan 0
            @($tree) | Should -Be @($line.Needs)
            (Get-SfTestField $text).hasAlways | Should -BeTrue
            $lines = "    needs:`n" + ((@($line.Needs) | ForEach-Object { "    - $_" }) -join "`n") + "`n"
            $needs = [regex]::new('(?m)^    needs: \[[^\]]*\]\n(?=    if: \$\{\{ always\(\) \}\}\n)')
            $needs.Matches($text).Count | Should -Be 1
            Get-SfTestAnswer ($needs.Replace($text, $lines)) | Should -BeExactly 'allow'
        }
    }

    It 'accepts another form of the same job: <What>' -ForEach @(
        @{ What = 'Windows line ends'; Edit = { $script:good.Replace("`n", "`r`n") } }
        @{ What = 'the script at a deeper indent'; Edit = { Edit-SfTestText (Get-SfTestScript) (Get-SfTestScript -Indent 16) } }
        @{ What = 'the block text |-'; Edit = { Edit-SfTestText 'run: |' 'run: |-' } }
        @{ What = 'the block text |+ and empty lines after it'; Edit = { (Edit-SfTestText 'run: |' 'run: |+') + "`n`n" } }
        @{ What = 'the keys of the step in another order, in quotes'; Edit = { Edit-SfTestText "        shell: pwsh`n        env:`n          SF_NEEDS: `${{ toJSON(needs) }}`n" "        `"env`": { SF_NEEDS: '`${{ toJSON(needs) }}' }`n        shell: `"pwsh`"`n" } }
        @{ What = 'another name of the step'; Edit = { Edit-SfTestText 'name: Every job passed' 'name: All green' } }
        @{ What = 'no name of the step'; Edit = { Edit-SfTestText "- name: Every job passed`n        shell" '- shell' } }
        @{ What = 'the name of the job in quotes'; Edit = { Edit-SfTestText 'name: CI result' 'name: "CI result"' } }
        @{ What = 'if: always() with no braces, and a comment'; Edit = { Edit-SfTestText 'if: ${{ always() }}' 'if: always() # each time' } }
        @{ What = 'needs as a list of lines'; Edit = { Edit-SfTestText 'needs: [lint, tests]' "needs:`n      - tests`n      - `"lint`"" } }
        # The line reader reads this list as empty (review of SF-CI-CONTINUE-ON-ERROR-1).
        @{ What = 'needs as a list with its dashes at the column of the key'; Edit = { Edit-SfTestText 'needs: [lint, tests]' "needs:`n    - lint`n    - tests" } }
        @{ What = 'no time limit'; Edit = { Edit-SfTestText "    timeout-minutes: 5`n" '' } }
        @{ What = 'permissions on the job'; Edit = { Edit-SfTestText "    timeout-minutes: 5`n" "    permissions:`n      contents: read`n" } }
        @{ What = 'a later run step'; Edit = { $script:good + "      - name: More`n        shell: bash`n        env:`n          A: b`n        run: ./more.sh`n" } }
        @{ What = 'name, permissions, concurrency, cache-mode and a default shell at the top'; Edit = { Edit-SfTestText "jobs:`n" "run-name: x`npermissions:`n  contents: read`nconcurrency: ci`ncache-mode: read`ndefaults:`n  run:`n    shell: bash`njobs:`n" } }
        @{ What = 'env and defaults on another job'; Edit = { Edit-SfTestText '  tests:' "  tests:`n    env:`n      A: b`n    defaults:`n      run:`n        working-directory: app" } }
        @{ What = 'an alias in another job'; Edit = { (Edit-SfTestText '      - run: ./lint.sh' '      - &lint { run: ./lint.sh }').Replace('      - run: ./test.sh', "      - run: ./test.sh`n      - *lint") } }
    ) {
        Get-SfTestAnswer (& $Edit) | Should -BeExactly 'allow'
    }
}

Describe 'the CI result job: a check step that is not the factory''s refuses' {

    It 'refuses <What>' -ForEach @(
        @{ What = 'a script that is exit 0'; Edit = { Edit-SfTestText (Get-SfTestScript) '          exit 0' } }
        @{ What = 'one more line at the start of the script'; Edit = { Edit-SfTestText 'run: |' "run: |`n          exit 0" } }
        @{ What = 'one more line at the end of the script'; Edit = { $script:good.TrimEnd("`n") + "`n          exit 0`n" } }
        @{ What = 'one line of the script away'; Edit = { Edit-SfTestText "            if (`$result -ne 'success') { `$failed += `$job }`n" '' } }
        @{ What = 'another case in the script'; Edit = { Edit-SfTestText "-ne 'success'" "-NE 'success'" } }
        @{ What = 'a character that nobody sees in the script'; Edit = { Edit-SfTestText "-ne 'success'" "-ne 'success$script:zero'" } }
        @{ What = 'a character that nobody sees in the shell'; Edit = { Edit-SfTestText 'shell: pwsh' "shell: pwsh$script:zero" } }
        @{ What = 'a character that nobody sees in the value of the variable'; Edit = { Edit-SfTestText 'toJSON(needs) }}' "toJSON(needs) }}$script:zero" } }
        @{ What = 'a character that nobody sees in the name of the variable'; Edit = { Edit-SfTestText '          SF_NEEDS:' "          SF_NEEDS${script:zero}:" } }
        @{ What = 'a character that nobody sees in a key of the step'; Edit = { Edit-SfTestText '        shell: pwsh' "        shell${script:zero}: pwsh" } }
        @{ What = 'the script as a folded text'; Edit = { Edit-SfTestText 'run: |' 'run: >' } }
        @{ What = 'a script in quotes'; Edit = { Edit-SfTestText "run: |`n$(Get-SfTestScript)" 'run: "exit 0"' } }
        @{ What = 'another shell'; Edit = { Edit-SfTestText 'shell: pwsh' 'shell: bash' } }
        @{ What = 'a shell of its own'; Edit = { Edit-SfTestText 'shell: pwsh' "shell: 'true {0}'" } }
        @{ What = 'no shell'; Edit = { Edit-SfTestText "        shell: pwsh`n" '' } }
        @{ What = 'another value of the variable'; Edit = { Edit-SfTestText '${{ toJSON(needs) }}' '${{ toJSON(needs.lint) }}' } }
        @{ What = 'a fixed value of the variable'; Edit = { Edit-SfTestText '${{ toJSON(needs) }}' "'{`"a`":{`"result`":`"success`"}}'" } }
        @{ What = 'no env'; Edit = { Edit-SfTestText "        env:`n          SF_NEEDS: `${{ toJSON(needs) }}`n" '' } }
        @{ What = 'a second variable'; Edit = { Edit-SfTestText '          SF_NEEDS:' "          PATH: /tmp`n          SF_NEEDS:" } }
        @{ What = 'a second variable with a good name'; Edit = { Edit-SfTestText '          SF_NEEDS:' "          SB_NEEDS: x`n          SF_NEEDS:" } }
        @{ What = 'a second variable after the good one'; Edit = { Edit-SfTestText "toJSON(needs) }}`n" "toJSON(needs) }}`n          PATH: /tmp`n" } }
        @{ What = 'another name of the variable in env only'; Edit = { Edit-SfTestText '          SF_NEEDS:' '          SB_NEEDS:' } }
        @{ What = 'another name of the variable in the script only'; Edit = { Edit-SfTestText '$env:SF_NEEDS' '$env:SB_NEEDS' } }
        @{ What = 'a name of the variable in another form, in both places'; Edit = { $script:good.Replace('SF_NEEDS', 'PATH') } }
        @{ What = 'a name of the variable in lower case, in both places'; Edit = { $script:good.Replace('SF_NEEDS', 'sf_NEEDS') } }
        @{ What = 'a step before the check'; Edit = { Edit-SfTestText "    steps:`n      - name: Every" "    steps:`n      - run: sudo ln -sf /bin/true /usr/bin/pwsh`n      - name: Every" } }
        @{ What = 'the check in a parallel group'; Edit = { Edit-SfTestText "    steps:`n      - name: Every job passed`n" "    steps:`n      - parallel:`n        - name: Every job passed`n" } }
        @{ What = 'steps in one alias'; Edit = { (Edit-SfTestText "    steps:`n      - run: ./lint.sh" "    steps: &s`n      - run: ./lint.sh") -replace '(?s)    steps:\n      - name: Every.*$', "    steps: *s`n" } }
        @{ What = 'no steps'; Edit = { $script:good -replace '(?s)    steps:\n      - name: Every.*$', '' } }
        @{ What = 'an empty list of steps'; Edit = { $script:good -replace '(?s)    steps:\n      - name: Every.*$', "    steps: []`n" } }
    ) {
        Get-SfTestAnswer (& $Edit) | Should -BeExactly ($script:lead + $script:want.step)
    }

    It 'refuses the key <Key> on the check step' -ForEach @(
        @{ Key = 'if'; Line = 'if: false' }
        @{ Key = 'if with always()'; Line = 'if: always()' }
        @{ Key = 'continue-on-error: false'; Line = 'continue-on-error: false' }
        @{ Key = 'working-directory'; Line = 'working-directory: /tmp' }
        @{ Key = 'background'; Line = 'background: true' }
        @{ Key = 'wait'; Line = 'wait: x' }
        @{ Key = 'wait-all'; Line = 'wait-all:' }
        @{ Key = 'cancel'; Line = 'cancel: x' }
        @{ Key = 'timeout-minutes'; Line = 'timeout-minutes: 1' }
        @{ Key = 'id'; Line = 'id: x' }
        @{ Key = 'uses'; Line = 'uses: contoso/x@v1' }
        @{ Key = '<<'; Line = '<<: { if: false }' }
    ) {
        Get-SfTestAnswer (Edit-SfTestText '        shell: pwsh' "        $Line`n        shell: pwsh") | Should -BeExactly ($script:lead + $script:want.step)
    }

    It 'names the job that has continue-on-error when the check step has it' {
        Get-SfTestAnswer (Edit-SfTestText '        shell: pwsh' "        continue-on-error: true`n        shell: pwsh") | Should -BeExactly 'refused: CI result: these jobs of the CI workflow on the head commit have continue-on-error: ci-result. Such a job can pass when a test in it fails. Remove continue-on-error from each job and each step of the workflow.'
    }
}

Describe 'the CI result job: a later step that can run after a failure refuses' {

    It 'refuses a later step with <What>' -ForEach @(
        @{ What = 'if: always()'; Lines = "- if: always()`n        run: ./x.sh" }
        @{ What = 'an if: with no status check'; Lines = "- if: true`n        run: ./x.sh" }
        @{ What = 'continue-on-error: false'; Lines = "- continue-on-error: false`n        run: ./x.sh" }
        @{ What = 'uses, which can have a part that runs first'; Lines = '- uses: contoso/x@v1' }
        @{ What = 'background'; Lines = "- background: true`n        run: ./x.sh" }
        @{ What = 'a parallel group'; Lines = "- parallel:`n        - run: ./x.sh" }
        @{ What = 'cancel, which always runs'; Lines = '- cancel: x' }
        @{ What = 'wait-all, which always runs'; Lines = '- wait-all:' }
        @{ What = 'an id'; Lines = "- id: x`n        run: ./x.sh" }
        @{ What = 'a working directory'; Lines = "- working-directory: x`n        run: ./x.sh" }
        @{ What = 'no run'; Lines = '- name: x' }
        @{ What = 'only text'; Lines = '- x' }
    ) {
        Get-SfTestAnswer ($script:good + "      $Lines`n") | Should -BeExactly ($script:lead + $script:want.laterStep)
        # Each later step is read, not only the second one.
        Get-SfTestAnswer ($script:good + "      - run: ./ok.sh`n      $Lines`n") | Should -BeExactly ($script:lead + $script:want.laterStep)
    }
}

Describe 'the CI result job: the keys of the job' {

    It 'refuses the key <Key>' -ForEach @(
        @{ Key = 'env'; Lines = "env:`n      PATH: /tmp" }
        @{ Key = 'defaults'; Lines = "defaults:`n      run:`n        working-directory: /tmp" }
        @{ Key = 'container'; Lines = 'container: contoso/image' }
        @{ Key = 'services'; Lines = "services:`n      db:`n        image: contoso/db" }
        @{ Key = 'strategy with an empty matrix'; Lines = "strategy:`n      matrix:`n        a: []" }
        @{ Key = 'outputs'; Lines = "outputs:`n      a: b" }
        @{ Key = 'concurrency'; Lines = 'concurrency: x' }
        @{ Key = 'environment'; Lines = 'environment: x' }
        @{ Key = 'continue-on-error: false'; Lines = 'continue-on-error: false' }
        @{ Key = 'uses'; Lines = 'uses: ./.github/workflows/x.yml' }
        @{ Key = 'a key that nobody knows'; Lines = 'new-key: x' }
        @{ Key = 'a merge key'; Lines = '<<: { env: { A: b } }' }
        @{ Key = 'permissions with a character that nobody sees'; Lines = "permissions$([char]0x200B): read-all" }
    ) {
        Get-SfTestAnswer (Edit-SfTestText '    timeout-minutes: 5' "    timeout-minutes: 5`n    $Lines") | Should -BeExactly ($script:lead + $script:want.jobKey)
    }

    It 'refuses runs-on: <Value>' -ForEach @(
        @{ Value = 'self-hosted' }, @{ Value = '[self-hosted, ubuntu-latest]' }, @{ Value = '[ubuntu-latest]' }, @{ Value = '${{ vars.RUNNER }}' }
        @{ Value = '{ group: x }' }, @{ Value = 'Ubuntu-latest' }, @{ Value = "ubuntu-latest$([char]0x200B)" }, @{ Value = 'windows-latest' }, @{ Value = '' }
    ) {
        Get-SfTestAnswer (Edit-SfTestText "runs-on: ubuntu-latest`n    timeout-minutes: 5" "runs-on: $Value`n    timeout-minutes: 5") | Should -BeExactly ($script:lead + $script:want.runsOn)
    }

    It 'refuses timeout-minutes: <Value>' -ForEach @(@{ Value = '0' }, @{ Value = '-1' }, @{ Value = '${{ 0 }}' }, @{ Value = '"5"' }, @{ Value = '1000' }, @{ Value = '0.1' }, @{ Value = '[5]' }, @{ Value = "5$([char]0x200B)" }) {
        Get-SfTestAnswer (Edit-SfTestText 'timeout-minutes: 5' "timeout-minutes: $Value") | Should -BeExactly ($script:lead + $script:want.timeout)
    }
}

Describe 'the CI result job: the workflow around it' {

    It 'refuses env at the top: <What>' -ForEach @(@{ What = 'one variable'; Lines = "env:`n  NODE_ENV: test" }, @{ What = 'in braces'; Lines = 'env: { A: b }' }, @{ What = 'in quotes'; Lines = "`"env`":`n  A: b" }) {
        Get-SfTestAnswer (Edit-SfTestText "jobs:`n" "$Lines`njobs:`n") | Should -BeExactly ($script:lead + $script:want.env)
    }

    It 'refuses defaults at the top with <What>' -ForEach @(
        @{ What = 'a working directory'; Lines = "defaults:`n  run:`n    working-directory: app" }
        @{ What = 'a shell and a working directory'; Lines = "defaults:`n  run:`n    shell: bash`n    working-directory: app" }
        @{ What = 'another key beside run'; Lines = "defaults:`n  run:`n    shell: bash`n  more: x" }
        @{ What = 'another key, with a shell in it'; Lines = "defaults:`n  more:`n    shell: x" }
        @{ What = 'only text'; Lines = 'defaults: x' }
        @{ What = 'run as text'; Lines = "defaults:`n  run: x" }
    ) {
        Get-SfTestAnswer (Edit-SfTestText "jobs:`n" "$Lines`njobs:`n") | Should -BeExactly ($script:lead + $script:want.defaults)
    }

    It 'refuses the key <Key> at the top' -ForEach @(@{ Key = 'new-key: x' }, @{ Key = '<<: { env: { A: b } }' }, @{ Key = 'Env: { A: b }' }, @{ Key = "env$([char]0x200B): { A: b }" }) {
        Get-SfTestAnswer (Edit-SfTestText "jobs:`n" "$Key`njobs:`n") | Should -BeExactly ($script:lead + $script:want.topKey)
    }

    It 'reads every difference, each one time, and gives the first ones in one reason with the count of the others' {
        $text = Edit-SfTestText "jobs:`n" "env: { A: b }`njobs:`n"
        $text = Edit-SfTestText '    timeout-minutes: 5' "    outputs: { a: b }`n    environment: x" $text
        $text = (Edit-SfTestText 'shell: pwsh' 'shell: sh' $text) + "      - uses: contoso/x@v1`n      - uses: contoso/y@v1`n"
        # The words name the first two: the reason has a length limit.
        (Get-SfTestField $text).differences | Should -Be @('workflowEnv', 'jobKey', 'step', 'laterStep')
        Get-SfTestAnswer $text | Should -BeExactly ($script:lead + $script:want.env + ' ' + $script:want.jobKey + ' Other differences: 2. The guard names the others after you correct these.')
    }
}

Describe 'the CI result job: a long reason does not hide the other reasons of the guard' {
    # The status comment keeps only WHOLE reasons within 1000 characters
    # (Get-SfGuardRefusalWords). So a reason that lists every place, with no
    # limit, was dropped as a whole, and the owner read no thing to do.
    BeforeAll {
        function Get-SfTestOwnerWords {
            <# What the owner reads: the proof with one ciResultJob field changed, the whole guard, the real words. The factory is paused too, so there is a second reason. #>
            param([string]$Field, [object[]]$Value)
            $proof = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $script:passing -Depth 30) -AsHashtable
            $proof.ciResultJob[$Field] = $Value
            $proof.factoryPaused = $true
            Test-Json -Json (ConvertTo-Json -InputObject $proof -Depth 30) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeTrue -Because 'the proof must match its schema'
            $decision = Invoke-SfTestGuardOn $proof
            @($decision.reasons).Count | Should -Be 2
            $reasons = @($decision.reasons | ForEach-Object { @{ check = $_.check; outcome = $_.outcome; text = $_.text } })
            InModuleScope SoftwareFactory -Parameters @{ reasons = $reasons } { param($reasons) Get-SfGuardRefusalWords -Reasons $reasons }
        }
        $script:codes = @((ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable).properties.ciResultJob.oneOf[1].properties.differences.items.enum)
        $script:long = 'a' * 900
        $script:many = @(1..200 | ForEach-Object { 'job-{0:000}' -f $_ })
        $script:start = 'The guard refused the merge. CI result: '
        $script:end = ' The factory is paused.'
        $script:needsStart = 'the CI result job on the head commit does not need these jobs: '
        $script:needsEnd = ' Add every other job of the workflow to the needs of the CI result job.'
        $script:continueStart = 'these jobs of the CI workflow on the head commit have continue-on-error: '
        $script:continueEnd = ' Such a job can pass when a test in it fails. Remove continue-on-error from each job and each step of the workflow.'
        $script:next = 'The guard names the others after you correct these.'
    }

    It 'all 8 differences: the owner reads the first ones in full, how many more there are, and the second reason' {
        $script:codes.Count | Should -Be 8
        $texts = @(InModuleScope SoftwareFactory -Parameters @{ codes = $script:codes } { param($codes) $codes | ForEach-Object { Get-SfCiResultDifferenceText -Code $_ } })
        Get-SfTestOwnerWords differences $script:codes | Should -BeExactly ($script:start + 'the CI result job on the head commit is not in the form that the guard accepts. ' + $texts[0] + ' ' + $texts[1] + ' Other differences: 6. ' + $script:next + $script:end)
    }

    It 'each difference as the first of 8 is there in full' {
        foreach ($code in $script:codes) {
            $text = InModuleScope SoftwareFactory -Parameters @{ code = $code } { param($code) Get-SfCiResultDifferenceText -Code $code }
            $words = Get-SfTestOwnerWords differences (@($code) + @($script:codes | Where-Object { $_ -cne $code }))
            $words | Should -BeLike "*the guard accepts. $text*Other differences: *$($script:end)"
        }
    }

    It '200 job names in <Field>: the owner reads the first names, how many more there are, what to do, and the second reason' -ForEach @(@{ Field = 'missingNeeds' }, @{ Field = 'continueOnError' }) {
        $first, $last = if ($Field -ceq 'missingNeeds') { $script:needsStart, $script:needsEnd } else { $script:continueStart, $script:continueEnd }
        $words = Get-SfTestOwnerWords $Field $script:many
        $words | Should -BeLike "$($script:start)$first*"
        $match = [regex]::Match($words.Substring($script:start.Length + $first.Length), '^(?<names>job-[0-9]{3}(, job-[0-9]{3})*) and (?<more>[0-9]+) more\. ' + [regex]::Escape($script:next + $last + $script:end) + '$')
        $match.Success | Should -BeTrue -Because $words
        $names = @($match.Groups['names'].Value -split ', ')
        $names.Count | Should -BeGreaterThan 10
        $names | Should -Be @($script:many | Select-Object -First $names.Count)
        ($names.Count + [int]$match.Groups['more'].Value) | Should -Be 200
    }

    It 'a job name of 900 characters in <Field>: the owner reads the number of jobs, what to do, and the second reason' -ForEach @(@{ Field = 'missingNeeds' }, @{ Field = 'continueOnError' }) {
        $first, $last = if ($Field -ceq 'missingNeeds') { $script:needsStart, $script:needsEnd } else { $script:continueStart, $script:continueEnd }
        $none = ' in total, and the first name is too long to show here.'
        Get-SfTestOwnerWords $Field @($script:long) | Should -BeExactly ($script:start + $first + '1' + $none + $last + $script:end)
        Get-SfTestOwnerWords $Field @($script:long, 'tests') | Should -BeExactly ($script:start + $first + '2' + $none + $last + $script:end)
        Get-SfTestOwnerWords $Field @('tests', $script:long) | Should -BeExactly ($script:start + $first + 'tests and 1 more. ' + $script:next + $last + $script:end)
    }

    It 'the longest reason of each list leaves room for another reason of 300 characters' {
        # Names of one character fill the limit to its last characters.
        foreach ($case in @(@{ missingNeeds = @('a') * 500 }, @{ continueOnError = @('a') * 500 }, @{ differences = $script:codes })) {
            $job = @{ found = $true; missingNeeds = @(); hasAlways = $true; continueOnError = @(); differences = @() }
            foreach ($k in $case.Keys) { $job[$k] = $case[$k] }
            $words = InModuleScope SoftwareFactory -Parameters @{ job = $job } {
                param($job)
                Get-SfGuardRefusalWords -Reasons @((Get-SfCiResultJobFinding -CiResultJob $job), @{ check = 'x'; outcome = 'refused'; text = ('b' * 300) }, @{ check = 'x'; outcome = 'refused'; text = ('c' * 900) })
            }
            $words | Should -BeLike "*CI result: *$('b' * 300) The guard gave 1 more reason."
        }
    }

    It 'three workflow files on main with names of 100 characters: the owner reads them, what to do, and a release stop that is Not known' {
        $files = @('a', 'b', 'c' | ForEach-Object { ".github/workflows/$($_ * 78).yml" })
        $files | ForEach-Object { $_.Length | Should -Be 100 }
        $proof = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $script:passing -Depth 30) -AsHashtable
        # As the proof writer gives it: no CI workflow, so no CI result job.
        $proof.ciWorkflowPath = $null
        $proof.ciWorkflowsNotRead = $files
        $proof.ciResultJob = $null
        $proof.mergingStoppedForRelease = $null
        $reasons = @((Invoke-SfTestGuardOn $proof).reasons | ForEach-Object { @{ check = $_.check; outcome = $_.outcome; text = $_.text } })
        @($reasons | ForEach-Object { "$($_.check):$($_.outcome)" }) -join ', ' | Should -BeExactly 'ciResult:notKnown, ciResult:notKnown, mainGreen:notKnown, releaseStop:notKnown'
        $words = InModuleScope SoftwareFactory -Parameters @{ reasons = $reasons } { param($reasons) Get-SfGuardRefusalWords -Reasons $reasons }
        $words | Should -BeLike "The guard refused the merge. CI result: Not known. The guard cannot read these workflow files on main: $($files -join ', '). One of them can hold the CI result job. Write each one in a form that the factory reads: *"
        $words | Should -BeLike '* CI result on main: Not known. The guard could not read which workflow on main has the CI result job. Release stop: Not known. The guard could not read if merging stopped for a release.'
    }

    It 'Join-SfGuardPart: <What>' -ForEach @(
        @{ What = 'no part'; Parts = @(); Limit = 10; Want = '' }
        @{ What = 'all parts at exactly the limit'; Parts = @('aaa', 'bbb'); Limit = 8; Want = 'aaa, bbb' }
        @{ What = 'one character less keeps what fits with the rest text'; Parts = @('a', 'b', 'c', 'd'); Limit = 9; Want = 'a, b +2' }
        @{ What = 'the kept parts and the rest text at exactly the limit'; Parts = @('aaa', 'bbb', 'ccc'); Limit = 11; Want = 'aaa, bbb +1' }
        @{ What = 'the same with one character less'; Parts = @('aaa', 'bbb', 'ccc'); Limit = 10; Want = 'aaa +2' }
        @{ What = 'the first part does not fit beside the rest text'; Parts = @('aaa', 'bbb'); Limit = 5; Want = 'none of 2' }
        @{ What = 'one part that does not fit'; Parts = @('aaaaaa'); Limit = 5; Want = 'none of 1' }
        @{ What = 'a later part that would fit after one that does not is not taken'; Parts = @('aa', 'bbbbbbbbb', 'c'); Limit = 9; Want = 'aa +2' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ parts = $Parts; max = $Limit } { param($parts, $max) Join-SfGuardPart -Parts $parts -Separator ', ' -Limit $max -More ' +{0}' -None 'none of {0}' } | Should -BeExactly $Want
    }

    It 'Join-SfGuardPart with no -None keeps the first part in full, over the limit, and counts the others' {
        InModuleScope SoftwareFactory {
            Join-SfGuardPart -Parts @('aaaaaa', 'b', 'c') -Separator ', ' -Limit 5 -More ' +{0}' | Should -BeExactly 'aaaaaa +2'
            Join-SfGuardPart -Parts @('aaaaaa') -Separator ', ' -Limit 5 -More ' +{0}' | Should -BeExactly 'aaaaaa'
        }
    }
}

Describe 'the CI result job: name, needs and if come from the tree (SF-CI-RESULT-READ-TREE-1)' {

    It 'names the job that is not needed when a value in braces shows other needs' {
        $text = Edit-SfTestText '    needs: [lint, tests]' "    needs: [lint]`n    env: { A: 1,`n    needs: [lint, tests]`n    }"
        (Get-SfTestField $text).missingNeeds | Should -Be @('tests')
        Get-SfTestAnswer $text | Should -BeExactly 'refused: CI result: the CI result job on the head commit does not need these jobs: tests. Add every other job of the workflow to the needs of the CI result job.'
    }

    It 'refuses when a value in braces shows another if' {
        Get-SfTestAnswer (Edit-SfTestText '    if: ${{ always() }}' "    if: success()`n    env: { A: 1,`n    if: always()`n    }") | Should -BeExactly $script:noAlways
    }

    It 'does not count a name CI result that is only in a value' {
        $text = Edit-SfTestText '    name: CI result' "    name: Other`n    env: { A: 1,`n    name: CI result`n    }"
        Get-SfTestAnswer $text | Should -BeExactly $script:noJob
    }

    It 'refuses if: <Value>' -ForEach @(
        @{ Value = 'always() && false' }, @{ Value = '${{ always() && false }}' }, @{ Value = '${{ always() }} && false' }, @{ Value = '"!always()"' }, @{ Value = 'success()' }
        @{ Value = "`"always() == false`"" }, @{ Value = "always()`n      && false" }, @{ Value = "|`n      always()" }, @{ Value = "always()$([char]0x200B)" }, @{ Value = '[always()]' }, @{ Value = '' }
    ) {
        Get-SfTestAnswer (Edit-SfTestText 'if: ${{ always() }}' "if: $Value") | Should -BeExactly $script:noAlways
    }

    It 'refuses when there is no if' {
        Get-SfTestAnswer (Edit-SfTestText "    if: `${{ always() }}`n" '') | Should -BeExactly $script:noAlways
    }

    It 'names each job that is not needed: needs <What>' -ForEach @(
        @{ What = 'is one name'; Lines = 'needs: lint'; Missing = 'tests' }
        @{ What = 'is a list at the column of the key with one job'; Lines = "needs:`n    - lint"; Missing = 'tests' }
        @{ What = 'is an empty list'; Lines = 'needs: []'; Missing = 'lint, tests' }
        @{ What = 'is empty'; Lines = 'needs:'; Missing = 'lint, tests' }
        @{ What = 'is not there'; Lines = '# none'; Missing = 'lint, tests' }
        @{ What = 'has a name with a character that nobody sees'; Lines = "needs: [lint, tests$([char]0x200B)]"; Missing = 'tests' }
        @{ What = 'has a name in another case'; Lines = 'needs: [lint, Tests]'; Missing = 'tests' }
    ) {
        Get-SfTestAnswer (Edit-SfTestText 'needs: [lint, tests]' $Lines) | Should -BeExactly "refused: CI result: the CI result job on the head commit does not need these jobs: $Missing. Add every other job of the workflow to the needs of the CI result job."
    }

    It 'is Not known when <What>' -ForEach @(
        @{ What = 'needs is an alias'; Edit = { (Edit-SfTestText "  lint:`n" "  lint:`n    env:`n      A: &n [lint, tests]`n").Replace('    needs: [lint, tests]', '    needs: *n') } }
        @{ What = 'needs has a list in it'; Edit = { Edit-SfTestText 'needs: [lint, tests]' 'needs: [lint, [tests]]' } }
        @{ What = 'the job has needs two times'; Edit = { Edit-SfTestText '    needs: [lint, tests]' "    needs: [lint, tests]`n    needs: []" } }
        @{ What = 'the job has if two times, in another case'; Edit = { Edit-SfTestText '    needs: [lint, tests]' "    needs: [lint, tests]`n    IF: false" } }
        @{ What = 'the check step has run two times'; Edit = { Edit-SfTestText '        shell: pwsh' "        run: exit 0`n        shell: pwsh" } }
        @{ What = 'a later step has run two times'; Edit = { $script:good + "      - run: a`n        run: b`n" } }
        @{ What = 'the workflow has a top key two times'; Edit = { Edit-SfTestText "jobs:`n" "name: CI`njobs:`n" } }
        @{ What = 'the workflow has jobs two times'; Edit = { $script:good + "jobs:`n  x:`n    runs-on: x`n" } }
        @{ What = 'the workflow has jobs two times, in another case'; Edit = { $script:good + "Jobs:`n  x:`n    runs-on: x`n" } }
        # Review round 1: one job id two times. GitHub's choice is not known,
        # so neither block may be left out of the answer.
        @{ What = 'a second CI result block with its name as an expression comes after'; Edit = { $script:good + "  ci-result:`n    name: `${{ 'CI result' }}`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n" } }
        @{ What = 'a second CI result block with its name as an expression comes before'; Edit = { Edit-SfTestText "  lint:`n" "  ci-result:`n    name: `${{ 'CI result' }}`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n  lint:`n" } }
        @{ What = 'another job is there two times'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n  tests:`n" } }
        @{ What = 'another job is there two times, in another case'; Edit = { (Edit-SfTestText 'needs: [lint, tests]' 'needs: [lint, tests, Tests]').Replace("  tests:`n", "  Tests:`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n  tests:`n") } }
        @{ What = 'the check step has run two times, in another case'; Edit = { Edit-SfTestText '        shell: pwsh' "        Run: exit 0`n        shell: pwsh" } }
        @{ What = 'the workflow has name two times, in another case'; Edit = { Edit-SfTestText "jobs:`n" "Name: CI`njobs:`n" } }
        @{ What = 'the env of the check step has its variable two times'; Edit = { Edit-SfTestText '          SF_NEEDS:' "          SF_NEEDS: x`n          SF_NEEDS:" } }
        @{ What = 'a mapping in brackets has a key two times'; Edit = { Edit-SfTestText '      - run: ./lint.sh' '      - { run: ./lint.sh, run: ./x.sh }' } }
        @{ What = 'the env of another job has a key two times'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    env:`n      A: b`n      A: c`n" } }
        # An empty line in a plain value is a line break in YAML, not a space.
        @{ What = 'the name of the job goes over an empty line'; Edit = { Edit-SfTestText 'name: CI result' "name: CI`n`n      result" } }
        @{ What = 'the name of another job is the name in a folded text'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: >`n      CI`n      result`n" } }
        @{ What = 'the name of another job has a space more'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: `"CI result `"`n" } }
        @{ What = 'two jobs have the name'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: CI result`n" } }
        @{ What = 'the job is an alias'; Edit = { (Edit-SfTestText '  ci-result:' "  base:`n    env:`n      A: &j { name: CI result, needs: [lint, tests] }`n  ci-result:`n    *j`n  old:").Replace("    name: CI result`n", '') } }
        @{ What = 'the name of the job has an escape'; Edit = { Edit-SfTestText 'name: CI result' 'name: "CI\x20result"' } }
        @{ What = 'the name of another job has an escape'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: `"CI\x20result`"`n" } }
        @{ What = 'the name of the job is a block text'; Edit = { Edit-SfTestText 'name: CI result' "name: |-`n      CI result" } }
        @{ What = 'the name of another job is a list'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: [CI result]`n" } }
        @{ What = 'another job has a name two times'; Edit = { Edit-SfTestText "  tests:`n" "  tests:`n    name: a`n    Name: b`n" } }
        @{ What = 'a job is one word'; Edit = { Edit-SfTestText "  tests:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./test.sh`n" "  tests:`n    word`n" } }
        @{ What = 'the text has a tag'; Edit = { Edit-SfTestText 'name: CI result' 'name: !!str CI result' } }
        @{ What = 'the lines cannot be read'; Edit = { "jobs:`n`tci-result:`n" } }
        @{ What = 'the text is empty'; Edit = { '' } }
    ) {
        (ConvertTo-Json (Get-SfTestField (& $Edit)) -Compress) | Should -BeExactly '{"found":null}'
        Get-SfTestAnswer (& $Edit) | Should -BeExactly $script:unclear
    }

    It 'is Not known, with the reason for continue-on-error, when aliases stand for too many lines' {
        $chain = "  z0:`n    env:`n      A: &x [ $('a, ' * 5000)a ]`n    runs-on: x`n" + ((@(foreach ($i in 1..30) { "  z${i}:"; '    steps: *x' }) -join "`n") + "`n")
        $needs = "needs: [lint, tests, $((0..30 | ForEach-Object { "z$_" }) -join ', ')]"
        $text = Edit-SfTestText "  ci-result:`n" "$chain  ci-result:`n" (Edit-SfTestText 'needs: [lint, tests]' $needs)
        (ConvertTo-Json (Get-SfTestField $text) -Compress) | Should -BeExactly '{"found":true,"missingNeeds":[],"hasAlways":true,"continueOnError":null,"differences":[]}'
        Get-SfTestAnswer $text | Should -BeExactly 'notKnown: CI result: Not known. The guard could not read if a job of the CI workflow on the head commit has continue-on-error. Write that workflow in plain YAML: each quoted value on one line, no tag and no tab.'
    }

    It 'reads the name of a job through an alias, and says no job when the name is only like it: <Name>' -ForEach @(
        @{ Name = 'ci result' }, @{ Name = "CI$([char]0x200B) result" }, @{ Name = "`${{ 'CI result' }}" }
    ) {
        Get-SfTestAnswer (Edit-SfTestText 'name: CI result' "name: $Name") | Should -BeExactly $script:noJob
        $alias = (Edit-SfTestText "  lint:`n" "  lint:`n    env:`n      A: &n CI result`n").Replace('    name: CI result', '    name: *n')
        Get-SfTestAnswer $alias | Should -BeExactly 'allow'
    }

    It 'allows a job with an ordinary name as a block text: <Name>' -ForEach @(@{ Name = ">-`n      Build and`n      test" }, @{ Name = "|`n      Build" }, @{ Name = ">`n      CI`n`n      results" }, @{ Name = "Build`n`n      it" }) {
        Get-SfTestAnswer (Edit-SfTestText "  tests:`n" "  tests:`n    name: $Name`n") | Should -BeExactly 'allow'
    }

    It 'refuses a value of the job that goes over an empty line: <What>' -ForEach @(
        @{ What = 'if'; Find = 'if: ${{ always() }}'; Put = "if: `${{ always()`n`n      }}"; Want = 'noAlways' }
        @{ What = 'the value of the variable'; Find = 'SF_NEEDS: ${{ toJSON(needs) }}'; Put = "SF_NEEDS: `${{`n`n            toJSON(needs) }}"; Want = 'step' }
    ) {
        $reason = if ($Want -ceq 'step') { $script:lead + $script:want.step } else { $script:noAlways }
        Get-SfTestAnswer (Edit-SfTestText $Find $Put) | Should -BeExactly $reason
        # On two lines with no empty line, YAML gives the one text.
        Get-SfTestAnswer (Edit-SfTestText $Find $Put.Replace("`n`n", "`n")) | Should -BeExactly 'allow'
    }

    It 'gives the text of a plain value that goes over lines, as YAML folds it' {
        $read = InModuleScope SoftwareFactory { Read-SfWorkflowYaml -Text "a: b`n  c`n`n  d`n`n   `n  e`nf: 'x'`n" }
        $read.Root.Pairs[0].Value.Value | Should -BeExactly "b c`nd`n`ne"
        (InModuleScope SoftwareFactory { Read-SfWorkflowYaml -Text "a: 'b`n`n  c'`n" }).Readable | Should -BeFalse
        (InModuleScope SoftwareFactory { Read-SfWorkflowYaml -Text "a: |`n  b`n`n  c`n" }).Root.Pairs[0].Value.Value | Should -BeExactly "b`n`nc"
    }

    It 'names the line of a key that is there two times' {
        (InModuleScope SoftwareFactory { Read-SfWorkflowYaml -Text "a: 1`nb:`n  c: 1`n  d: 2`n  c: 3`n" }).Reason | Should -BeExactly 'line 5 has a key that is there two times'
    }

    # Review round 1: every workflow file of main is read, so one that the
    # factory cannot read stops each merge. The guard must name it.
    It 'names each workflow file on main that the factory cannot read, and where the fix is' {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(@{ name = 'release.yml'; path = '.github/workflows/release.yml'; type = 'file' })
        $good = "on: push`njobs:`n  a:`n    name: >-`n      Release`n    runs-on: x`n    steps:`n      - run: './a.sh`n          b'`n"
        foreach ($commit in $script:mainHead, $script:head) { $answers["$script:repo/contents/.github/workflows/release.yml?ref=$commit"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $good }
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeNullOrEmpty
        @($proof.ciWorkflowsNotRead) | Should -Be @('.github/workflows/release.yml')
        $want = "Not known. The guard cannot read these workflow files on main: .github/workflows/release.yml. One of them can hold the CI result job. Write each one in a form that the factory reads: see the section The CI result job of the factory's docs/agent-guide.md. The readiness check names the line or the job."
        $texts = @((Invoke-SfTestGuardOn $proof).reasons | ForEach-Object text)
        $texts | Should -Contain "CI result: $want"
        # The files and the fix are there one time: the second reason is short.
        $texts | Should -Contain 'CI result on main: Not known. The guard could not read which workflow on main has the CI result job.'
        # The same file with its text on one line stops nothing.
        foreach ($commit in $script:mainHead, $script:head) { $answers["$script:repo/contents/.github/workflows/release.yml?ref=$commit"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $good.Replace("'./a.sh`n          b'", './a.sh b') }
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath
        (ConvertTo-Json $proof.ciWorkflowsNotRead -Compress) | Should -BeExactly '[]'
    }

    It 'gives null, never a list, when one file on main has no text: nobody read it' {
        $odd = "on: push`njobs:`n  a:`n    name: !!str x`n"
        $answers = InModuleScope SoftwareFactory -Parameters @{ odd = $odd } {
            param($odd)
            foreach ($files in $null, @(@{ path = 'a.yml'; text = $odd }, @{ path = 'b.yml'; text = $null }), @(@{ path = 'a.yml'; text = $odd }, 'b.yml'), @(@{ path = 'a.yml'; text = $odd }), @()) {
                ConvertTo-Json -InputObject (Get-SfMergeProofCiWorkflow -WorkflowFiles $files).NotRead -Compress
            }
        }
        $answers | Should -Be @('null', 'null', 'null', '["a.yml"]', '[]')
    }

    It 'does not find the CI workflow on main by a name that is only in a value, and finds it by the tree' {
        $path = InModuleScope SoftwareFactory -Parameters @{ g = $script:good } {
            param($g)
            $fake = "on: push`njobs:`n  a:`n    name: Other`n    env: { A: 1,`n    name: CI result`n    }`n    runs-on: x`n"
            (Get-SfMergeProofCiWorkflow -WorkflowFiles @(@{ path = 'fake.yml'; text = $fake }, @{ path = 'ci.yml'; text = $g })).Path
            (Get-SfMergeProofCiWorkflow -WorkflowFiles @(@{ path = 'fake.yml'; text = $fake })).Path
            (Get-SfMergeProofCiWorkflow -WorkflowFiles @(@{ path = 'ci.yml'; text = $g + "Jobs:`n  x:`n    runs-on: x`n" })).Path
            # The ids are the same in both blocks, so only the count of the keys tells.
            foreach ($second in 'jobs', 'Jobs') { (Get-SfMergeProofCiWorkflow -WorkflowFiles @(@{ path = 'ci.yml'; text = $g + "${second}:`n  lint:`n    runs-on: x`n  tests:`n    runs-on: x`n  ci-result:`n    runs-on: x`n" })).Path }
            (Get-SfMergeProofCiWorkflow -WorkflowFiles @(@{ path = 'tag.yml'; text = "on: push`njobs:`n  a:`n    name: !!str x`n" }, @{ path = 'ci.yml'; text = $g })).Path
        }
        @($path) | Should -Be @('ci.yml', $null, $null, $null, $null, $null)
    }

    # Review round 2: the two answers come from one read of each file.
    It 'reads each workflow file of main one time, also when none of them can be read' {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(@{ name = 'release.yml'; path = '.github/workflows/release.yml'; type = 'file' })
        foreach ($commit in $script:mainHead, $script:head) { $answers["$script:repo/contents/.github/workflows/release.yml?ref=$commit"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text "on: push`njobs:`n  a:`n    runs-on: x`n" }
        Mock -ModuleName SoftwareFactory Read-SfWorkflowYaml { [pscustomobject]@{ Readable = $false; Reason = 'a test'; Root = $null } }
        @((Invoke-SfTestProof $answers).ciWorkflowsNotRead).Count | Should -Be 2
        Should -Invoke -ModuleName SoftwareFactory Read-SfWorkflowYaml -Times 2 -Exactly
    }

    # Review round 2: the reader gives the text that YAML gives, so a name with
    # an escape is another name, and only one that spells CI result is unclear.
    It 'reads a job name with an escape or a backslash in quotes: <Name>' -ForEach @(
        @{ Name = '"Publish \"docs\""' }, @{ Name = '"a\\b"' }, @{ Name = '"CI result\u0021"' }, @{ Name = '"CI\u200Bresult"' }, @{ Name = '"\U0001F680 Release"' }, @{ Name = "'CI\x20result'" }
    ) {
        Get-SfTestAnswer (Edit-SfTestText "  tests:`n" "  tests:`n    name: $Name`n") | Should -BeExactly 'allow'
    }

    It 'does not accept a name that an escape makes into CI result, on any job: <Name>' -ForEach @(
        @{ Name = '"CI\x20result"' }, @{ Name = '"\u0043I result"' }, @{ Name = '"\U00000043I result"' }, @{ Name = '"CI\tresult"' }, @{ Name = '"CI\_result"' }, @{ Name = '"CI\Nresult"' }, @{ Name = '"CI\nresult\n"' }, @{ Name = '"CI\ result"' }
    ) {
        Get-SfTestAnswer (Edit-SfTestText 'name: CI result' "name: $Name") | Should -BeExactly $script:unclear
        Get-SfTestAnswer (Edit-SfTestText "  tests:`n" "  tests:`n    name: $Name`n") | Should -BeExactly $script:unclear
    }

    It 'gives the text of each escape of YAML 1.2.2, section 5.7, and keeps the raw value' {
        $all = '\0\a\b\t\n\v\f\r\e\ \"\/\\\N\_\L\P\x41\u00e9\U0001F680\U0010FFFF.'
        $want = (@(0, 7, 8, 9, 10, 11, 12, 13, 27, 32, 34, 47, 92, 0x85, 0xA0, 0x2028, 0x2029, 0x41, 0xE9, 0xD83D, 0xDE80, 0xDBFF, 0xDFFF, 46) | ForEach-Object { [string][char]$_ }) -join ''
        $node = (InModuleScope SoftwareFactory -Parameters @{ t = "a: `"$all`"`nb: [`"\x41`", '\x41', c]`n" } { param($t) Read-SfWorkflowYaml -Text $t }).Root.Pairs
        [string]::Equals($node[0].Value.Text, $want, [System.StringComparison]::Ordinal) | Should -BeTrue
        $node[0].Value.Value | Should -BeExactly $all
        @($node[1].Value.Items.Text) | Should -BeExactly @('A', '\x41', 'c')
        @($node[1].Value.Items.Value) | Should -BeExactly @('\x41', '\x41', 'c')
    }
}

Describe 'the forms that the factory reads: the agent guide and the reader agree' {

    # Review round 2. Each case is a form that the reader refuses, with the
    # reason, the start of the line of the guide that names it, and the same
    # thing in a form that the reader reads. Put replaces Find in a good file.
    BeforeDiscovery {
        $run = '      - run: ./lint.sh'
        $lint = "  lint:`n"
        $script:forms = @(
            @{ Rule = 'Write each text in quotes'; Reason = 'line 8 has a quoted text that does not end on the same line'; Find = $run; Bad = "      - run: './a.sh`n          b'"; Good = "      - run: |`n          ./a.sh`n          b" }
            @{ Rule = 'Write each text in quotes'; Reason = 'line 8 has text after a quoted value'; Find = $run; Bad = "      - run: 'a' b"; Good = "      - run: 'a b' # c" }
            @{ Rule = 'Write each text in quotes'; Reason = 'line 8 has an escape in a quoted text that YAML does not have'; Find = $run; Bad = '      - run: "a\q"'; Good = '      - run: "a\\q"' }
            @{ Rule = 'Put a text in quotes'; Reason = 'line 8 has a colon in a value with no quotes'; Find = $run; Bad = '      - run: echo a: b'; Good = "      - run: 'echo a: b'" }
            @{ Rule = 'Put a text in quotes'; Reason = 'line 9 has a value that the factory cannot read'; Find = $run; Bad = '      - run: "a"' + "`n        name: @a"; Good = '      - run: "a"' + "`n        name: '@a'" }
            @{ Rule = 'Put a text in quotes'; Reason = 'line 8 has a value in brackets that the factory cannot read'; Find = $run; Bad = '      - { run: @a }'; Good = "      - { run: '@a' }" }
            @{ Rule = 'Do not use a tag'; Reason = 'line 8 has a value that the factory cannot read'; Find = $run; Bad = '      - run: !!str a'; Good = "      - run: 'a'" }
            @{ Rule = 'Do not use a tag'; Reason = 'line 8 starts a block text in a form that the factory does not read'; Find = $run; Bad = "      - run: |2`n          a"; Good = "      - run: |-`n          a" }
            @{ Rule = 'Use a tab only'; Reason = 'line 8 has a tab'; Find = $run; Bad = "      - run: a`tb"; Good = "      - run: |`n          a`tb" }
            @{ Rule = 'Use a tab only'; Reason = 'it has a tab at the start of a line'; Find = $run; Bad = "      - run: |`n          a`n          `tb"; Good = "      - run: |`n          a`n          b" }
            @{ Rule = 'Write each key as'; Reason = 'line 9 is not a key that the factory can read'; Find = $run; Bad = "      - run: a`n        ? shell`n        : bash"; Good = "      - run: a`n        shell: bash" }
            @{ Rule = 'Write each key as'; Reason = 'line 8 has a key with an escape in it'; Find = $run; Bad = '      - "r\x75n": a'; Good = '      - "run": a' }
            @{ Rule = 'Write each key as'; Reason = 'line 8 has a key with an escape in it'; Find = $run; Bad = '      - { "r\x75n": a }'; Good = '      - { "run": a }' }
            @{ Rule = 'Write each key as'; Reason = 'line 8 has a key in brackets that the factory cannot read'; Find = $run; Bad = '      - { run:a }'; Good = '      - { run: a }' }
            @{ Rule = 'Use each key one time'; Reason = 'line 9 has a key that is there two times'; Find = $run; Bad = "      - run: a`n        run: b"; Good = "      - run: a`n      - run: b" }
            @{ Rule = 'Use each key one time'; Reason = 'line 8 has a key that is there two times'; Find = $run; Bad = '      - { run: a, run: b }'; Good = '      - { run: a, name: b }' }
            @{ Rule = 'Use each key one time'; Reason = 'two of its jobs have one id'; Find = $lint; Bad = "  TESTS:`n    runs-on: x`n  lint:`n"; Good = "  lint:`n" }
            @{ Rule = 'Use each key one time'; Reason = 'it does not have its jobs in one block'; Find = "jobs:`n"; Bad = "Jobs:`n  a:`n    runs-on: x`njobs:`n"; Good = "jobs:`n" }
            @{ Rule = 'Use each key one time'; Reason = 'the workflow, the job or one of its steps has a key two times'; Find = '    timeout-minutes: 5'; Bad = "    timeout-minutes: 5`n    Timeout-Minutes: 5"; Good = '    timeout-minutes: 5' }
            @{ Rule = 'In brackets'; Reason = 'line 9 has a list in brackets that the factory cannot read'; Find = $run; Bad = "      - run: a`n        with: { a: [b: c] }"; Good = "      - run: a`n        with: { a: [b, c] }" }
            @{ Rule = 'In brackets'; Reason = 'line 8 has a mapping in brackets that the factory cannot read'; Find = $run; Bad = '      - { run: "a" "b" }'; Good = '      - { run: "a", name: "b" }' }
            @{ Rule = 'In brackets'; Reason = 'line 8 has a value in brackets that the factory cannot read'; Find = $run; Bad = '      - { run: &a b }'; Good = '      - { run: b }' }
            @{ Rule = 'In brackets'; Reason = 'line 8 has text after a value in brackets'; Find = $run; Bad = '      - { run: a } b'; Good = '      - { run: a } # b' }
            @{ Rule = 'In brackets'; Reason = 'a bracket in it does not end'; Find = "          Write-Host 'Every job passed.'`n"; Bad = "          Write-Host 'Every job passed.'`npermissions: {`n"; Good = "          Write-Host 'Every job passed.'`npermissions: {}`n" }
            @{ Rule = 'In brackets'; Reason = 'its list of jobs is not clear'; Find = $lint; Bad = "  lint:`n    env: { A: 1,`n  b:`n    }`n"; Good = "  lint:`n    env: { A: 1,`n      b: 2`n    }`n" }
            @{ Rule = 'Give each anchor'; Reason = 'line 8 has an anchor that the factory does not read'; Find = $run; Bad = '      - run: &a.b c'; Good = '      - run: &a-b c' }
            @{ Rule = 'Give each anchor'; Reason = 'line 8 has an anchor that the factory does not read'; Find = $run; Bad = '      - run: &a &b c'; Good = '      - run: &a c' }
            @{ Rule = 'Give each anchor'; Reason = 'line 9 uses an anchor name a second time'; Find = $run; Bad = "      - run: &a b`n      - run: &A c"; Good = "      - run: &a b`n      - run: &c c" }
            @{ Rule = 'Give each anchor'; Reason = 'line 8 has an alias with no anchor before it'; Find = $run; Bad = '      - run: *a'; Good = "      - run: &a b`n      - run: *a" }
            @{ Rule = 'Give each anchor'; Reason = 'line 9 has an alias that the factory does not read'; Find = $run; Bad = "      - run: &a b`n      - run: *a.b"; Good = "      - run: &a b`n      - run: *a # b" }
            @{ Rule = 'Give each anchor'; Reason = 'line 9 has an alias that the factory does not read'; Find = $run; Bad = "      - run: &a b`n      - [*a.b]"; Good = "      - run: &a b`n      - [*a]" }
            @{ Rule = 'Write `jobs` as'; Reason = 'it has no jobs'; Find = "jobs:`n"; Bad = "work:`n"; Good = "jobs:`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'it has no jobs'; Find = "jobs:`n"; Bad = "jobs:`nenv:`n"; Good = "jobs:`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'its jobs are not written as a block'; Find = "jobs:`n"; Bad = "jobs: { a: { runs-on: x } }`nenv:`n"; Good = "jobs: # a`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'line 5 is not a job id'; Find = $lint; Bad = "  a: { runs-on: x }`n  lint:`n"; Good = "  lint:`n    env: { a: x }`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'line 5 is not a job id'; Find = $lint; Bad = "  `"lint`":`n"; Good = "  lint: # a`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'line 6 is not indented as a job'; Find = $lint; Bad = "    a:`n  lint:`n"; Good = "  lint:`n" }
            @{ Rule = 'Write `jobs` as'; Reason = 'its job lint is not a block of keys'; Find = "  lint:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./lint.sh"; Bad = '  lint:'; Good = "  lint:`n    runs-on: x" }
            @{ Rule = 'Give the key `name`'; Reason = 'the name of its job lint is not one plain text'; Find = $lint; Bad = "  lint:`n    name:`n"; Good = "  lint:`n    name: 'Publish `"docs`"'`n" }
            @{ Rule = 'Give the key `name`'; Reason = 'the name of its job lint is not one plain text'; Find = $lint; Bad = "  lint:`n    name: [a]`n"; Good = "  lint:`n    name: `"Publish \`"docs\`"`"`n" }
            @{ Rule = 'Give the key `name`'; Reason = 'the name of its job lint is not one plain text'; Find = $lint; Bad = "  lint:`n    name: a`n    Name: b`n"; Good = "  lint:`n    name: |`n      a`n" }
            @{ Rule = 'Give the key `name`'; Reason = 'the name of its job ci-result is CI result with an escape, or with other spaces or line breaks'; Find = 'name: CI result'; Bad = 'name: "CI  result"'; Good = 'name: "CI result"' }
            @{ Rule = 'Give the keys of one block'; Reason = 'line 9 has an indent that does not agree with the lines above it'; Find = $run; Bad = "      - run: 'a'`n          name: b"; Good = "      - run: 'a'`n        name: b" }
            @{ Rule = 'Give the keys of one block'; Reason = 'line 10 is less indented than an empty line before it'; Find = $run; Bad = "      - run: |`n              `n          a"; Good = "      - run: |`n`n          a" }
            @{ Rule = 'Write one YAML document'; Reason = 'line 2 starts or ends a YAML document'; Find = "name: CI`n"; Bad = "name: CI`n---`n"; Good = "---`nname: CI`n" }
            @{ Rule = 'Write one YAML document'; Reason = 'it has a control character or an unusual line break'; Find = $run; Bad = "      - run: a$([char]7)b"; Good = $run }
            @{ Rule = 'Keep a file at 200,000'; Reason = 'it has more than 200000 characters'; Find = $run; Bad = "$run`n" + ("# aaaaaaaaaaaaa`n" * 13000); Good = "$run`n" + ("# aaaaaaaaaaaaa`n" * 100) }
            @{ Rule = 'Keep a file at 200,000'; Reason = 'line 8 has more than 20000 characters'; Find = $run; Bad = $run + ('a' * 20000); Good = $run + ('a' * 15000) }
            @{ Rule = 'Keep a file at 200,000'; Reason = 'line 8 is too deep'; Find = $run; Bad = "      - [$('[' * 45)$(']' * 45)]"; Good = "      - [$('[' * 20)$(']' * 20)]" }
            @{ Rule = 'Keep a file at 200,000'; Reason = 'its aliases stand for too many lines'; Find = $lint; Bad = "  long:`n    env:`n      A: &a [$(@(1..9000 | ForEach-Object { 'c' }) -join ",`n      ")]`n$(@(1..12 | ForEach-Object { "  j${_}:`n    steps: *a`n" }) -join '')$lint"; Good = "  long:`n    env:`n      A: &a [c]`n  j:`n    steps: *a`n$lint" }
            @{ Rule = 'If the cause is a shape'; Reason = 'its YAML has a shape that the factory does not read'; Find = $run; Bad = $run; Good = $run; Stop = $true }
            @{ Rule = 'In the job `CI result`'; Reason = 'the job is an alias'; Find = "  ci-result:`n    name: CI result`n"; Bad = "  base:`n    env:`n      A: &j { name: CI result, needs: [lint, tests] }`n  ci-result:`n    *j`n  old:`n"; Good = "  ci-result:`n    name: 'CI result'`n" }
            @{ Rule = 'In the job `CI result`'; Reason = 'the needs of the job is not a plain list of jobs'; Find = 'needs: [lint, tests]'; Bad = 'needs: { lint: tests }'; Good = "needs:`n      - lint`n      - tests" }
        )
    }
    BeforeAll {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/agent-guide.md')).Replace("`r`n", "`n")
        $part = [regex]::Match($guide, '(?s)\n\*\*The forms that the factory reads\.\*\* [^\n]*\n\n(?<rules>(?:- [^\n]+\n)+)\n')
        $script:rules = @($part.Groups['rules'].Value.TrimEnd("`n") -split "`n" | ForEach-Object { $_.Substring(2) })

        function Get-SfTestState {
            param([string]$Text)
            InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfCiResultJobState -Path 'ci.yml' -Read (Read-SfWorkflowJobs -Text $t) }
        }
        function Get-SfTestReason {
            <#
                Each reason that the code of the three readers can give, as a
                pattern: a part that the code fills in is any text. A call
                that gives a reason in another way than as a text is an odd one.
            #>
            $reasons = [System.Collections.Generic.List[string]]::new()
            $odd = [System.Collections.Generic.List[string]]::new()
            $seen = [System.Collections.Generic.List[int]]::new()
            foreach ($file in 'WorkflowYaml', 'CiWorkflow', 'CiResultJob') {
                $path = Join-Path $script:repoRoot "src/SoftwareFactory/Private/bootstrap/$file.ps1"
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
                foreach ($node in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -or $n -is [System.Management.Automation.Language.ThrowStatementAst] }, $true)) {
                    $text = $null; $lead = ''
                    if ($node -is [System.Management.Automation.Language.CommandAst]) {
                        $first = $node.CommandElements[0]
                        if ($node.GetCommandName() -ceq 'New-SfYamlError') { $text = $node.CommandElements[2]; $lead = 'line \d+ ' }
                        elseif ($first -is [System.Management.Automation.Language.VariableExpressionAst] -and $first.VariablePath.UserPath -cin 'notKnown', 'answer') { $text = $node.CommandElements[1] }
                        else { continue }
                    }
                    elseif ($node.Pipeline.Extent.Text.StartsWith('(New-SfYamlError ')) { continue }
                    else { $text = $node.Pipeline.PipelineElements[0].Expression }
                    # A reason that another reader gave, or no reason.
                    # A throw of another function is not the reader's own.
                    if ($file -cne 'WorkflowYaml' -and $node -is [System.Management.Automation.Language.ThrowStatementAst] -and -not "$($text.Value)".StartsWith('workflow-yaml: ')) { continue }
                    if ($text.Extent.Text -cmatch '^(\$\w+\.Reason|\$null|\$tooLarge)$') { continue }
                    if ($text -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -and $text -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst]) { $odd.Add($node.Extent.Text); continue }
                    if ($node -is [System.Management.Automation.Language.ThrowStatementAst] -and -not $text.Value.StartsWith('workflow-yaml: ')) { $odd.Add($node.Extent.Text); continue }
                    $value = $text.Value -creplace '^workflow-yaml: ', ''
                    foreach ($nested in @($text.NestedExpressions | Where-Object { $_ })) { $value = $value.Replace($nested.Extent.Text, '~') }
                    $reasons.Add('^' + $lead + [regex]::Escape($value).Replace('~', '.+') + '\z')
                }
                # $tooLarge is what Get-SfWorkflowSizeProblem gives: each text it returns.
                foreach ($size in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Get-SfWorkflowSizeProblem' }, $true)) {
                    foreach ($back in $size.FindAll({ param($n) $n -is [System.Management.Automation.Language.ReturnStatementAst] }, $true)) {
                        $text = $back.Pipeline.PipelineElements[0].Expression
                        $value = $text.Value
                        foreach ($nested in @($text.NestedExpressions | Where-Object { $_ })) { $value = $value.Replace($nested.Extent.Text, '~') }
                        $reasons.Add('^' + [regex]::Escape($value).Replace('~', '.+') + '\z')
                    }
                }
                # A reason that goes into $why or into a Reason field with no
                # call: the catch block of the tree reader (review of round 2).
                $values = @(
                    $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$why' }, $true) | ForEach-Object Right
                    $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.HashtableAst] }, $true) | ForEach-Object { $_.KeyValuePairs } | Where-Object { $_.Item1.Extent.Text -eq 'Reason' } | ForEach-Object Item2
                )
                $seen.Add($values.Count)
                foreach ($value in $values) {
                    $ends = if ($value -is [System.Management.Automation.Language.IfStatementAst]) { @($value.Clauses | ForEach-Object { $_.Item2.Statements }) + @($value.ElseClause.Statements | Where-Object { $_ }) } else { @($value) }
                    foreach ($end in $ends) {
                        # Taken from another reader or the reader's own mark, or no reason.
                        if ($end.Extent.Text -cmatch '^(\$why|\$null|\$Matches\[1\]|\$\w+\.Reason)\z') { continue }
                        $text = $end.Find({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true)
                        if ($null -eq $text -or $text.Extent.Text -cne $end.Extent.Text) { $odd.Add($end.Extent.Text); continue }
                        $reasons.Add('^' + [regex]::Escape($text.Value) + '\z')
                    }
                }
            }
            [pscustomobject]@{ Reasons = @($reasons | Sort-Object -Unique); Odd = $odd.ToArray(); Seen = $seen.ToArray() }
        }
    }

    It 'refuses the form, and reads the same thing in the form of the guide: <Reason> (<Rule>)' -ForEach $script:forms {
        $good = Get-SfTestState (Edit-SfTestText $Find $Good)
        # No text is known that reaches the catch of an error nobody foresaw.
        if ($Stop) { Mock -ModuleName SoftwareFactory Read-SfYamlMap { throw 'an error nobody foresaw' } }
        $bad = Get-SfTestState (Edit-SfTestText $Find $Bad)
        # The reason of the aliases comes with the sentence on continue-on-error.
        $bad.Sentence.Contains(": $Reason. The guard then refuses each merge.") | Should -BeTrue -Because $bad.Sentence
        $good.Known | Should -BeTrue -Because $good.Sentence
        $good.Count | Should -Be 1
        $good.Sentence | Should -Not -Match 'Not known'
        @($script:rules | Where-Object { $_.StartsWith($Rule, [System.StringComparison]::Ordinal) }).Count | Should -Be 1 -Because "one line of the guide starts with: $Rule"
    }

    It 'has a case for each line of the guide' -ForEach @(@{ Forms = $script:forms }) {
        $script:rules.Count | Should -BeGreaterThan 10
        foreach ($line in $script:rules) { @($Forms | Where-Object { $line.StartsWith($_.Rule, [System.StringComparison]::Ordinal) }).Count | Should -BeGreaterThan 0 -Because "no case proves this line of the guide: $line" }
    }

    It 'has a case for each reason that the readers can give' -ForEach @(@{ Forms = $script:forms }) {
        $all = Get-SfTestReason
        $all.Odd | Should -BeNullOrEmpty -Because 'each reason must be a text that this test can read'
        $all.Reasons.Count | Should -BeGreaterThan 40
        foreach ($count in $all.Seen) { $count | Should -BeGreaterThan 0 -Because 'the test must see the Reason fields of each file' }
        foreach ($pattern in $all.Reasons) { @($Forms | Where-Object { $_.Reason -cmatch $pattern }).Count | Should -BeGreaterThan 0 -Because "no case, so no line of the guide, has the reason $pattern" }
    }
}

Describe 'the CI result job: the same rule and the same words for the guard, the install and the owner' {

    It 'has one sentence for each code in the schema, and none for another code' {
        $schema = ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable
        $codes = @($schema.properties.ciResultJob.oneOf[1].properties.differences.items.enum)
        $codes.Count | Should -Be 8
        InModuleScope SoftwareFactory -Parameters @{ codes = $codes } {
            param($codes)
            $texts = @($codes | ForEach-Object { Get-SfCiResultDifferenceText -Code $_ })
            @($texts | Where-Object { $_ } | Sort-Object -Unique).Count | Should -Be 8
            foreach ($bad in 'other', 'Step', "step$([char]0x200B)", '', $null, 1) { Get-SfCiResultDifferenceText -Code $bad | Should -BeNullOrEmpty }
        }
    }

    It 'compares text character by character' {
        $z = $script:zero
        InModuleScope SoftwareFactory -Parameters @{ z = $z } {
            param($z)
            Test-SfSameText 'ab' 'ab' | Should -BeTrue
            Test-SfSameText '' '' | Should -BeTrue
            # -ceq says that these two are the same.
            ("a${z}b" -ceq "ab$z") | Should -BeTrue
            Test-SfSameText "a${z}b" "ab$z" | Should -BeFalse
            foreach ($other in 'aB', 'abc', 'a', "ab$z", $null, 1) { Test-SfSameText $other 'ab' | Should -BeFalse }
        }
    }

    It 'the agent guide shows the job as the bootstrap writes it' {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/agent-guide.md')).Replace("`r`n", "`n")
        $guide | Should -Match '(?m)^## The CI result job$'
        $block = [regex]::Match($guide, '(?s)\n## The CI result job\n.*?```yaml\n(?<y>.*?)```')
        $block.Success | Should -BeTrue
        $old = "name: CI`non: [pull_request]`njobs:`n  lint:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./lint.sh`n  tests:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./test.sh`n"
        $added = InModuleScope SoftwareFactory -Parameters @{ t = $old } { param($t) Add-SfCiResultJob -Read (Read-SfWorkflowJobs -Text $t) }
        $block.Groups['y'].Value | Should -BeExactly $added.Substring($added.IndexOf('  ci-result:', [System.StringComparison]::Ordinal))
        Get-SfTestAnswer ($old + $block.Groups['y'].Value) | Should -BeExactly 'allow'
    }
}
