#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-CONTINUE-ON-ERROR-1: which jobs of a workflow have continue-on-error
# (design section 5, Merging, and How the factory reads a workflow for the
# guard). A builder's branch writes the workflow, so each case that hides the
# key is an attack: it must name the job, or be Not known. No case may read as
# "no job has it".
#
# Each case holds one text. The answer of a case is the whole answer (Known
# and the exact job ids), so a reader that finds the wrong job fails too.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function Get-SfTestContinue {
        <# The answer for one workflow text, as "known: a, b" or "not known: <reason>". #>
        param([string]$Text)
        $answer = InModuleScope SoftwareFactory -Parameters @{ t = $Text } {
            param($t)
            $read = Read-SfWorkflowJobs -Text $t
            if (-not $read.Readable) { return [pscustomobject]@{ Known = $false; Reason = "lines: $($read.Reason)"; Jobs = @() } }
            Get-SfWorkflowContinueOnError -Path 'ci.yml' -Read $read
        }
        if ($answer.Known) { "known: $($answer.Jobs -join ', ')" } else { "not known: $($answer.Reason)" }
    }

    function New-SfTestWorkflow {
        <#
            A workflow with the jobs lint and tests and the CI result job.
            -Job: lines of the job tests. -Step: lines of its second step,
            each with the indent of the step's keys.
        #>
        param([string]$Job = '', [string]$Step = '', [string]$Top = '')
        $lines = @(
            'name: CI', 'on:', '  pull_request:'
            $(if ($Top) { $Top })
            'jobs:'
            '  lint:', '    runs-on: ubuntu-latest', '    steps:', '      - run: ./lint.sh'
            '  tests:'
            $(if ($Job) { $Job })
            '    runs-on: ubuntu-latest', '    steps:'
            '      - uses: actions/checkout@v4', '      - name: Tests', '        run: ./test.sh'
            $(if ($Step) { $Step })
            '  ci-result:', '    name: CI result', '    needs: [lint, tests]', '    if: ${{ always() }}', '    runs-on: ubuntu-latest'
            '    steps:', '      - run: ./result.sh', ''
        )
        $lines -join "`n"
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'continue-on-error: the job that has it is named' {

    It 'names no job in a workflow without it' {
        Get-SfTestContinue (New-SfTestWorkflow) | Should -BeExactly 'known: '
    }

    It 'on the job and on the step, only the plain word false passes: <Value>' -ForEach @(
        @{ Value = 'false'; Want = 'known: ' }
        @{ Value = 'false # a comment'; Want = 'known: ' }
        @{ Value = '&off false'; Want = 'known: ' }
        @{ Value = 'true'; Want = 'known: tests' }
        @{ Value = 'True'; Want = 'known: tests' }
        @{ Value = 'yes'; Want = 'known: tests' }
        @{ Value = 'False'; Want = 'known: tests' }
        @{ Value = "'false'"; Want = 'known: tests' }
        @{ Value = '"false"'; Want = 'known: tests' }
        @{ Value = '${{ matrix.experimental }}'; Want = 'known: tests' }
        @{ Value = '${{ false }}'; Want = 'known: tests' }
        @{ Value = ''; Want = 'known: tests' }
        @{ Value = '# only a comment'; Want = 'known: tests' }
        @{ Value = 'null'; Want = 'known: tests' }
        # Characters that a PowerShell -ceq does not see (review round 1).
        @{ Value = "false$([char]0x200B)"; Want = 'known: tests' }
        @{ Value = "fal$([char]0xAD)se"; Want = 'known: tests' }
        @{ Value = '[false]'; Want = 'known: tests' }
        @{ Value = "false`n          true"; Want = 'known: tests' }
        @{ Value = "`n          true"; Want = 'known: tests' }
        @{ Value = "|`n          false"; Want = 'known: tests' }
        @{ Value = '!!bool true'; Want = 'not known: *' }
        @{ Value = '*nowhere'; Want = 'not known: *' }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Job "    continue-on-error: $Value") | Should -BeLike $Want
        Get-SfTestContinue (New-SfTestWorkflow -Step "        continue-on-error: $Value") | Should -BeLike $Want
    }

    It 'names each job that has it, in the order of the file, and the CI result job too' {
        $text = (New-SfTestWorkflow -Job '    continue-on-error: true').Replace('      - run: ./result.sh', "      - run: ./result.sh`n        continue-on-error: true")
        Get-SfTestContinue $text | Should -BeExactly 'known: tests, ci-result'
    }

    It 'names a job that calls a reusable workflow and has it' {
        $text = "on: pull_request`njobs:`n  call:`n    uses: ./.github/workflows/tests.yml`n    continue-on-error: true`n  r:`n    name: CI result`n    needs: call`n    if: always()`n"
        Get-SfTestContinue $text | Should -BeExactly 'known: call'
    }

    It 'finds the key in another form: <Case>' -ForEach @(
        @{ Case = 'double quotes'; Step = '        "continue-on-error": true' }
        @{ Case = 'single quotes'; Step = "        'continue-on-error': true" }
        @{ Case = 'a space before the colon'; Step = '        continue-on-error : true' }
        @{ Case = 'quotes and spaces before the colon'; Step = '        "continue-on-error"   :   true' }
        @{ Case = 'another case'; Step = '        Continue-On-Error: true' }
        # The same key two times is Not known (SF-CI-RESULT-STEP-1, review
        # round 1; CiResultJob.Tests.ps1). A second spelling still counts.
        @{ Case = 'false first and true after it, in another case'; Step = "        continue-on-error: false`n        Continue-On-Error: true" }
        @{ Case = 'a new step in braces'; Step = '      - { run: ./x.sh, continue-on-error: true }' }
        @{ Case = 'a new step in braces, quoted, no space'; Step = '      - {"run":"./x.sh","continue-on-error":true}' }
        @{ Case = 'braces over more than one line'; Step = "      - {`n          run: ./x.sh, # }`n          continue-on-error:`n            true`n        }" }
        @{ Case = 'braces with the colon on the next line'; Step = "      - { run: ./x.sh, `"continue-on-error`"`n          : true }" }
        @{ Case = 'braces with no value'; Step = '      - { run: ./x.sh, continue-on-error }' }
        @{ Case = 'braces with a colon and no value'; Step = '      - { run: ./x.sh, continue-on-error: }' }
        @{ Case = 'the first key of a step'; Step = "      - continue-on-error: true`n        run: ./x.sh" }
        @{ Case = 'a step under its own dash'; Step = "      -`n        run: ./x.sh`n        continue-on-error: true" }
        @{ Case = 'a step in a parallel group'; Step = "      - parallel:`n          - run: ./x.sh`n            continue-on-error: true" }
        @{ Case = 'after a run block'; Step = "      - run: |`n          ./x.sh`n        continue-on-error: true" }
        @{ Case = 'after a run block that ends with a comment line'; Step = "      - run: |`n          ./x.sh`n          # note`n        # note`n        continue-on-error: true" }
        @{ Case = 'after an empty run block'; Step = "      - run: |`n        continue-on-error: true" }
        @{ Case = 'after a value that looks like a block text'; Step = "      - name: `"run: |`"`n        continue-on-error: true" }
        @{ Case = 'after a value that ends with a bar'; Step = "      - name: a |`n        continue-on-error: true" }
        @{ Case = 'after a plain value over two lines that ends with a bar'; Step = "      - name: a`n          |`n        continue-on-error: true" }
        @{ Case = 'after a comment that looks like a block text'; Step = "      # run: |`n        continue-on-error: true" }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Step $Step) | Should -BeExactly 'known: tests'
    }

    It 'counts the key under <Key> with a character that PowerShell does not see' -ForEach @(
        @{ Key = 'env' }, @{ Key = 'with' }, @{ Key = 'outputs' }, @{ Key = 'strategy' }, @{ Key = 'secrets' }, @{ Key = 'services' }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Job "    ${Key}$([char]0x200B):`n      continue-on-error: true") | Should -BeExactly 'known: tests'
        if ($Key -in 'env', 'with') { Get-SfTestContinue (New-SfTestWorkflow -Step "        ${Key}$([char]0x200B):`n          continue-on-error: true") | Should -BeExactly 'known: tests' }
    }

    # A name is free only at the place where GitHub lets the writer choose the
    # names (review round 1). At another place the same word leaves nothing out.
    It 'counts the key in <Case>' -ForEach @(
        @{ Case = 'a service, beside its image'; Job = "    services:`n      db:`n        image: x`n        continue-on-error: true" }
        @{ Case = 'a service whose id is the key'; Job = "    services:`n      continue-on-error:`n        continue-on-error: true" }
        @{ Case = 'a list under services'; Job = "    services:`n      - continue-on-error: true" }
        @{ Case = 'the credentials of a service'; Job = "    services:`n      db:`n        credentials:`n          continue-on-error: true" }
        @{ Case = 'the container'; Job = "    container:`n      image: x`n      continue-on-error: true" }
        @{ Case = 'a services block in another key'; Job = "    defaults:`n      services:`n        continue-on-error: true" }
        @{ Case = 'an env block in another key'; Job = "    defaults:`n      env:`n        continue-on-error: true" }
        @{ Case = 'services in a step'; Step = "        services:`n          continue-on-error: true" }
        @{ Case = 'outputs in a step'; Step = "        outputs:`n          continue-on-error: true" }
        @{ Case = 'strategy in a step'; Step = "        strategy:`n          continue-on-error: true" }
        @{ Case = 'secrets in a step'; Step = "        secrets:`n          continue-on-error: true" }
        @{ Case = 'with in a service'; Job = "    services:`n      db:`n        with:`n          continue-on-error: true" }
        @{ Case = 'the steps of a merge key'; Job = "    <<:`n      steps:`n        - run: x`n          continue-on-error: true" }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Job "$Job" -Step "$Step") | Should -BeExactly 'known: tests'
    }

    It 'finds it with the steps at the column of the key steps' {
        $text = "on: pull_request`njobs:`n  tests:`n    runs-on: x`n    steps:`n    - run: ./test.sh`n      continue-on-error: true`n    - run: b`n    timeout-minutes: 5`n"
        Get-SfTestContinue $text | Should -BeExactly 'known: tests'
    }

    It 'finds it with Windows line ends' {
        Get-SfTestContinue ((New-SfTestWorkflow -Step '        continue-on-error: true') -replace "`n", "`r`n") | Should -BeExactly 'known: tests'
        Get-SfTestContinue ((New-SfTestWorkflow -Step '        continue-on-error: false') -replace "`n", "`r`n") | Should -BeExactly 'known: '
    }
}

Describe 'continue-on-error: an anchor and an alias' {

    It 'names the job that gets a step through an alias, and the job that defines it' {
        $text = "on: pull_request`njobs:`n  a:`n    runs-on: x`n    steps:`n      - &soft`n        run: ./a.sh`n        continue-on-error: true`n  b:`n    runs-on: x`n    steps:`n      - *soft`n  c:`n    runs-on: x`n    steps:`n      - run: ./c.sh`n"
        Get-SfTestContinue $text | Should -BeExactly 'known: a, b'
    }

    It 'names a job that gets the key from a place that is not a job: <Case>' -ForEach @(
        @{ Case = 'a step that is an env mapping'; Env = "  X: &soft`n    run: ./a.sh`n    continue-on-error: true"; Step = '      - *soft' }
        @{ Case = 'a step list'; Env = "  X: &soft`n    - run: ./a.sh`n      continue-on-error: true"; Step = "      - parallel: *soft" }
        @{ Case = 'an anchor on an alias'; Env = "  X: &soft`n    run: ./a.sh`n    continue-on-error: true`n  Y: &again`n    *soft"; Step = '      - *again' }
        @{ Case = 'a merge key'; Env = "  X: &soft`n    continue-on-error: true"; Step = "      - run: ./a.sh`n        <<: *soft" }
        @{ Case = 'a merge key with a list'; Env = "  X: &soft`n    continue-on-error: true"; Step = "      - run: ./a.sh`n        <<: [*soft]" }
        @{ Case = 'an alias as the value, also of false'; Env = '  X: &soft false'; Step = "      - run: ./a.sh`n        continue-on-error: *soft" }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Top "env:`n$Env" -Step $Step) | Should -BeExactly 'known: tests'
    }

    It 'reads an anchor again when its alias is at another place: <Case>' -ForEach @(
        # In a step, env holds free names. In defaults it does not.
        @{ Case = 'the free place first'; First = "    steps:`n      - *x"; Then = '    defaults: *x' }
        @{ Case = 'the free place last'; First = '    defaults: *x'; Then = "    steps:`n      - *x" }
    ) {
        Get-SfTestContinue "on: pull_request`nenv:`n  X: &x { env: { continue-on-error: 1 } }`njobs:`n  tests:`n$First`n$Then`n" | Should -BeExactly 'known: tests'
    }

    It 'finds a step whose anchor is in an env of the same job' {
        $text = "on: pull_request`njobs:`n  tests:`n    env:`n      X: &soft`n        run: ./a.sh`n        continue-on-error: true`n    steps:`n      - *soft`n"
        Get-SfTestContinue $text | Should -BeExactly 'known: tests'
    }

    It 'reads anchors and aliases that bring no such key' {
        $text = "on: pull_request`njobs:`n  a:`n    env: &vars # shared`n      A: 1`n    runs-on: x`n    steps: &steps`n    - &check`n      uses: actions/checkout@v4`n    - run: ./a.sh`n  b:`n    env: *vars`n    runs-on: x`n    steps:`n      - *check # the same`n      - run: ./b.sh`n  c:`n    runs-on: x`n    steps: *steps`n"
        Get-SfTestContinue $text | Should -BeExactly 'known: '
    }

    It 'reads aliases of aliases in a short time: each is read one time' {
        # 3 to the power 13 steps, 1594323, if each alias were read again. 30
        # seconds is far more than one read of each takes on a slow machine.
        $lines = @('on: pull_request', 'env:', '  A0: &a0 { run: x }')
        foreach ($i in 1..13) { $lines += "  A${i}: &a$i { parallel: [ *a$($i - 1), *a$($i - 1), *a$($i - 1) ] }" }
        $text = ($lines -join "`n") + "`njobs:`n  a:`n    runs-on: x`n    steps:`n      - *a13`n"
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Get-SfTestContinue $text | Should -BeExactly 'known: '
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 30
        Get-SfTestContinue $text.Replace('{ run: x }', '{ run: x, continue-on-error: true }') | Should -BeExactly 'known: a'
    }
}

Describe 'continue-on-error: a long or large text ends in a short time' {

    BeforeAll {
        function New-SfTestChain {
            <# A workflow whose job a has an alias at the end of a chain of $Count anchors. $Jobs more jobs have the same alias. #>
            param([int]$Count, [string]$First, [int]$Jobs = 0)
            $lines = @('on: pull_request', 'env:', "  A0: &a0 { $First }") + @(foreach ($i in 1..$Count) { "  A${i}: &a$i { p: *a$($i - 1) }" }) + 'jobs:'
            $lines += @(foreach ($i in 0..$Jobs) { "  j${i}:"; "    steps: [ *a$Count ]" })
            ($lines -join "`n") + "`n"
        }
    }

    It 'reads a chain of 5000 aliases to its end, with no error' {
        # A walk that called itself for each alias stopped with "call depth
        # overflow" at 5000 after 86 seconds (review round 1). This walk takes
        # about 2 seconds, so 30 is far from both.
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Get-SfTestContinue (New-SfTestChain -Count 5000 -First 'run: x') | Should -BeExactly 'known: '
        Get-SfTestContinue (New-SfTestChain -Count 5000 -First 'continue-on-error: true') | Should -BeExactly 'known: j0'
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 30
    }

    It 'gives Not known when many jobs read one long chain: the count is for the whole file' {
        Get-SfTestContinue (New-SfTestChain -Count 1000 -First 'run: x' -Jobs 9) | Should -BeExactly 'known: '
        Get-SfTestContinue (New-SfTestChain -Count 1000 -First 'run: x' -Jobs 109) | Should -BeExactly 'not known: its aliases stand for too many lines'
    }

    It 'gives Not known when one long list is behind the alias of many jobs' {
        $text = "on: pull_request`nenv:`n  X: &x [ $('a, ' * 5000)a ]`njobs:`n" + (@(foreach ($i in 0..99) { "  j${i}:"; "    steps: *x" }) -join "`n") + "`n"
        Get-SfTestContinue $text | Should -BeExactly 'not known: its aliases stand for too many lines'
    }

    It 'gives Not known for a text or a line over the limit, and reads one at the limit' {
        $base = New-SfTestWorkflow
        $fill = { param($length) $left = $length - $base.Length; $rows = [Math]::Floor($left / 100); (("#$('x' * 98)`n") * $rows) + ('#' * ($left - 100 * $rows)) }
        $atLimit = $base + (& $fill 200000)
        $atLimit.Length | Should -Be 200000
        Get-SfTestContinue $atLimit | Should -BeExactly 'known: '
        Get-SfTestContinue ($atLimit + '#') | Should -BeExactly 'not known: lines: it has more than 200000 characters'
        Get-SfTestContinue ($base + ('#' * 20000)) | Should -BeExactly 'known: '
        $row = @($base -split "`n").Count
        Get-SfTestContinue ($base + ('#' * 20001)) | Should -BeExactly "not known: lines: line $row has more than 20000 characters"
    }
}

Describe 'continue-on-error: the words in another place do not count' {

    It 'does not name a job for <Case>' -ForEach @(
        @{ Case = 'a run block'; Step = "      - run: |`n          cat <<X`n          continue-on-error: true`n          X" }
        @{ Case = 'a run block with > and -'; Step = "      - run: >-`n          echo`n          continue-on-error: true" }
        @{ Case = 'a run block with an empty line and a deeper line'; Step = "      - run: |`n`n          a`n`n            continue-on-error: true`n" }
        @{ Case = 'a comment line'; Step = '        # continue-on-error: true' }
        @{ Case = 'a comment after a value'; Step = '        shell: bash # continue-on-error: true' }
        @{ Case = 'a quoted value'; Step = "        shell: `"continue-on-error: true`"" }
        @{ Case = 'a quoted value with each escape of YAML'; Step = '        shell: "\0\a\b\t\n\v\f\r\e\ \"\/\\\N\_\L\P\x41\u0041\U0001F600"' }
        @{ Case = 'a quoted Windows path with double backslashes'; Step = '        shell: "C:\\dir\\new"' }
        @{ Case = 'a Windows path in single quotes'; Step = "        shell: 'C:\dir\q'" }
        @{ Case = 'an env variable'; Step = "        env:`n          continue-on-error: true" }
        @{ Case = 'an input of an action'; Step = "      - uses: a/b@v1`n        with:`n          continue-on-error: true" }
        @{ Case = 'an input in braces'; Step = "      - { uses: a/b@v1, with: { continue-on-error: true } }" }
        @{ Case = 'another key that contains the word'; Step = '        x-continue-on-error: true' }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Step $Step) | Should -BeExactly 'known: '
    }

    It 'does not name a job for a matrix variable or an output with that name' {
        Get-SfTestContinue (New-SfTestWorkflow -Job "    strategy:`n      matrix:`n        continue-on-error: [true, false]`n    outputs:`n      continue-on-error: x") | Should -BeExactly 'known: '
    }

    It 'does not name a job for <Case> with that name' -ForEach @(
        @{ Case = 'a service'; Job = "    services:`n      continue-on-error:`n        image: x`n        ports: [ 1 ]" }
        @{ Case = 'a variable of a service'; Job = "    services:`n      db:`n        env:`n          continue-on-error: 1" }
        @{ Case = 'a variable of the container'; Job = "    container:`n      image: x`n      env:`n        continue-on-error: 1" }
        @{ Case = 'a variable of the job'; Job = "    env:`n      continue-on-error: 1" }
        @{ Case = 'an input of a called workflow'; Job = "    with:`n      continue-on-error: 1" }
        @{ Case = 'a secret of a called workflow'; Job = "    secrets:`n      continue-on-error: 1" }
        @{ Case = 'an input of a step in a parallel group'; Job = "    steps:`n      - parallel:`n          - uses: a/b@v1`n            with:`n              continue-on-error: 1" }
    ) {
        Get-SfTestContinue "on: pull_request`njobs:`n  tests:`n    runs-on: x`n$Job`n" | Should -BeExactly 'known: '
    }

    It 'does not name a job for a job with that name, and names it when it has the key' {
        Get-SfTestContinue "on: pull_request`njobs:`n  continue-on-error:`n    runs-on: x`n" | Should -BeExactly 'known: '
        Get-SfTestContinue "on: pull_request`njobs:`n  continue-on-error:`n    continue-on-error: true`n" | Should -BeExactly 'known: continue-on-error'
    }

    It 'does not name a job for the key outside the jobs' {
        Get-SfTestContinue (New-SfTestWorkflow -Top "env:`n  continue-on-error: true") | Should -BeExactly 'known: '
    }
}

Describe 'continue-on-error: a shape the reader does not read is Not known, never "no job has it"' {

    It 'gives Not known for <Case>' -ForEach @(
        # Each text here holds the key, or could hide it, for at least one YAML reader.
        @{ Case = 'an escape in a quoted key'; Step = '        "continue\x2don-error": true'; Why = 'a key with an escape in it' }
        @{ Case = 'an escape in a quoted key in braces'; Step = '      - { run: x, "continue\u002don-error": true }'; Why = 'a key with an escape in it' }
        @{ Case = 'an escape that YAML does not have'; Step = '        shell: "a\q"'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'an escape in capitals that YAML does not have'; Step = '        shell: "a\T"'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'an escape with too few digits'; Step = '        shell: "a\x2"'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'an escape past the last character of Unicode'; Step = '        shell: "\U00110000"'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'a Windows path that YAML refuses'; Step = '        shell: "C:\dir"'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'such an escape in braces'; Step = '      - { run: "a\q" }'; Why = 'an escape in a quoted text that YAML does not have' }
        @{ Case = 'a key written with a question mark'; Step = "        ? continue-on-error`n        : true"; Why = 'is not a key that the factory can read' }
        @{ Case = 'a key written with a question mark in braces'; Step = '      - { run: x, ? continue-on-error : true }'; Why = 'a value in brackets that the factory cannot read' }
        @{ Case = 'a dash with only a character that PowerShell does not see'; Step = "      - $([char]0x200B)`n        continue-on-error: true"; Why = 'a colon in a value with no quotes' }
        @{ Case = 'a key over two lines'; Step = "        `"continue-on-\`n        error`": true"; Why = 'does not end on the same line' }
        @{ Case = 'a key with a question mark and the value in it'; Step = '        ? continue-on-error: true'; Why = 'is not a key that the factory can read' }
        @{ Case = 'a dash at the column of the keys'; Step = '        - continue-on-error: true'; Why = 'is not a key that the factory can read' }
        @{ Case = 'a comment before the colon'; Step = '        continue-on-error #: true'; Why = 'is not a key that the factory can read' }
        @{ Case = 'a deeper line after a list item'; Step = "      - 'x'`n        continue-on-error: true"; Why = 'an indent that does not agree' }
        @{ Case = 'a tab in the line that continues a value'; Step = "        shell: a`n          b`tc"; Why = 'has a tab' }
        @{ Case = 'two anchors on one value'; Step = '        shell: &a &b x'; Why = 'an anchor that the factory does not read' }
        @{ Case = 'a tag before the key'; Step = '        !!str continue-on-error: true'; Why = 'is not a key that the factory can read' }
        @{ Case = 'an anchor before the key'; Step = '        &k continue-on-error: true'; Why = 'is not a key that the factory can read' }
        @{ Case = 'a key that is an alias'; Step = "        shell: &k continue-on-error`n        *k : true"; Why = 'is not a key that the factory can read' }
        @{ Case = 'a key that is an alias, in braces'; Step = "        shell: &k continue-on-error`n      - { run: x, *k : true }"; Why = 'a key in brackets that the factory cannot read' }
        @{ Case = 'braces with no space after the colon'; Step = '      - { run: x, continue-on-error:true }'; Why = 'a key in brackets that the factory cannot read' }
        @{ Case = 'a pair in a list in brackets'; Step = '      - parallel: [ run: x, continue-on-error: true ]'; Why = 'a list in brackets that the factory cannot read' }
        @{ Case = 'a tab after the colon'; Step = "        continue-on-error:`ttrue"; Why = 'has a tab' }
        @{ Case = 'a tab before the colon'; Step = "        continue-on-error`t: true"; Why = 'has a tab' }
        @{ Case = 'a quoted text over more than one line that opens a false block text'; Step = "      - name: `"x`n     run: |`n        `"`n        continue-on-error: true"; Why = 'does not end on the same line' }
        @{ Case = 'the same with single quotes'; Step = "      - name: 'x`n          run: |`n          '`n        continue-on-error: true"; Why = 'does not end on the same line' }
        @{ Case = 'a block text with an indent number'; Step = "      - run: |1`n          x`n        continue-on-error: true"; Why = 'starts a block text in a form' }
        @{ Case = 'a block text whose first empty line is longer than its text'; Step = "      - run: |`n                `n          x`n        continue-on-error: true"; Why = 'less indented than an empty line' }
        @{ Case = 'an anchor name used two times, one in another case'; Step = "        shell: &a x`n      - &A`n        run: y"; Why = 'an anchor name a second time' }
        @{ Case = 'an alias in another case than its anchor'; Step = "        shell: &a x`n      - run: *A"; Why = 'an alias with no anchor before it' }
        @{ Case = 'an anchor name used two times'; Step = "        shell: &a x`n      - &a`n        run: y`n        continue-on-error: true"; Why = 'an anchor name a second time' }
        @{ Case = 'a line end that only YAML 1.1 knows'; Step = "        # note$([char]0x2028)        continue-on-error: true"; Why = 'unusual line break' }
        @{ Case = 'the line end U+0085'; Step = "        # note$([char]0x85)        continue-on-error: true"; Why = 'unusual line break' }
        @{ Case = 'a carriage return alone'; Step = "        # note`r        continue-on-error: true"; Why = 'unusual line break' }
        @{ Case = 'a value with a colon and no quotes'; Step = '        shell: a continue-on-error: true'; Why = 'a colon in a value with no quotes' }
        @{ Case = 'the key on the line that continues a value'; Step = "        shell: a`n          continue-on-error: true"; Why = 'a colon in a value with no quotes' }
        @{ Case = 'the key deeper than its step'; Step = "        shell: `"a`"`n          continue-on-error: true"; Why = 'an indent that does not agree' }
        @{ Case = 'the key less deep than its step'; Step = '       continue-on-error: true'; Why = '*' }
        @{ Case = 'a bracket that does not end'; Step = '      - { run: x'; Why = '*' }
        @{ Case = 'text after a bracket'; Step = '      - { run: x } continue-on-error: true'; Why = 'text after a value in brackets' }
        @{ Case = 'text after a quoted value'; Step = '        shell: "a" continue-on-error: true'; Why = 'text after a quoted value' }
        @{ Case = 'braces inside a value in braces'; Step = '      - { run: ${{ x }}, continue-on-error: true }'; Why = 'a mapping in brackets that the factory cannot read' }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Step $Step) | Should -BeLike "not known: *$Why*"
    }

    It 'gives Not known when a second document or a second jobs key follows: <Case>' -ForEach @(
        @{ Case = 'a second document'; Tail = "---`njobs:`n  tests:`n    continue-on-error: true`n" }
        @{ Case = 'the end of the document'; Tail = "...`n" }
        @{ Case = 'a second document inside a bracket'; Tail = "env:`n  X: [ a,`n---`n  ]`n" }
        @{ Case = 'a second jobs key'; Tail = "jobs:`n  tests:`n    runs-on: x`n" }
        @{ Case = 'a second jobs key in another case'; Tail = "Jobs:`n  tests:`n    continue-on-error: true`n" }
    ) {
        Get-SfTestContinue ((New-SfTestWorkflow) + $Tail) | Should -BeLike 'not known: *'
    }

    It 'gives Not known for two <Case> with the same jobs: which one counts is not known' -ForEach @(
        @{ Case = 'jobs keys'; Second = 'jobs'; Want = 'line 5 has a key that is there two times' }
        @{ Case = 'jobs keys, one in another case'; Second = 'Jobs'; Want = 'it does not have its jobs in one block' }
    ) {
        $job = "  tests:`n    runs-on: x`n"
        Get-SfTestContinue "on: pull_request`njobs:`n$job${Second}:`n$job    continue-on-error: true`n" | Should -BeExactly "not known: $Want"
    }

    It 'gives Not known when the reader stops on an error nothing foresaw' {
        Mock -ModuleName SoftwareFactory Read-SfYamlMap { throw 'an error nobody foresaw' }
        Get-SfTestContinue (New-SfTestWorkflow) | Should -BeExactly 'not known: its YAML has a shape that the factory does not read'
    }

    It 'gives Not known when the two readers do not see the same jobs' {
        # The line reader takes the last line "jobs:", which is text here.
        $real = "on: pull_request`njobs:`n  tests:`n    continue-on-error: true`n    runs-on: x`n"
        Get-SfTestContinue ($real + "env:`n  X: `"`njobs:`n  tests:`n    runs-on: x`n  `"`n") | Should -BeLike 'not known: *'
        $answer = InModuleScope SoftwareFactory -Parameters @{ t = $real } {
            param($t)
            $read = Read-SfWorkflowJobs -Text $t
            $read.Jobs[0].Id = 'other'
            Get-SfWorkflowContinueOnError -Path 'ci.yml' -Read $read
        }
        $answer.Known | Should -BeFalse
        $answer.Reason | Should -BeExactly 'its list of jobs is not clear'
        @($answer.Jobs).Count | Should -Be 0
    }

    It 'gives Not known for a text that is too deep, with no error: <Case>' -ForEach @(
        @{ Case = 'brackets'; Deep = "env:`n  X: " + ('[' * 3000) + (']' * 3000) }
        @{ Case = 'dashes'; Deep = "env:`n  X:`n    " + ('- ' * 3000) + 'a' }
        @{ Case = 'keys'; Deep = (0..300 | ForEach-Object { (' ' * $_) + 'a:' }) -join "`n" }
    ) {
        Get-SfTestContinue (New-SfTestWorkflow -Top $Deep) | Should -BeLike 'not known: *is too deep'
    }
}

Describe 'continue-on-error: real workflows are read' {

    It 'reads each workflow of the factory and each workflow the bootstrap writes, and names only the job that runs the decider''s model' {
        $texts = [ordered]@{}
        foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot '.github/workflows') -File) +
            @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap') -Filter '*.yml' -File)) {
            $texts[$file.Name] = [System.IO.File]::ReadAllText($file.FullName)
        }
        $texts['new CI workflow'] = InModuleScope SoftwareFactory { New-SfCiWorkflowText -DefaultBranch 'main' }
        $texts.Count | Should -BeGreaterOrEqual 5
        $texts.Contains('ci.yml') | Should -BeTrue
        # Changed on purpose by SF-DECIDER-WORKFLOW-1: a model step that fails
        # gives a not-sure answer. That workflow is no CI: it has no CI result
        # job, so no test hides behind the key.
        $soft = 'factory-decider.yml'
        foreach ($name in @($texts.Keys | Where-Object { $_ -cne $soft })) { Get-SfTestContinue $texts[$name] | Should -BeExactly 'known: ' -Because $name }
        Get-SfTestContinue $texts[$soft] | Should -BeExactly 'known: answer'
        $texts[$soft] | Should -Not -Match 'CI result|pull_request|push:'
    }

    It 'reads a target workflow with a matrix, services, containers, a list over lines and expressions' {
        $text = @'
---
# A usual CI.
name: "Build & test"
run-name: ${{ github.actor }} runs CI

on:
  push:
    branches: [ main, 'release/**' ]
    tags-ignore: [
      'v0.*',   # old
      "beta"
    ]
  pull_request:
  schedule:
    - cron: '30 5 * * 1,3'
  workflow_dispatch:
    inputs:
      level:
        description: 'Log level: one of three'
        type: choice
        options:
        - info
        - debug

permissions: {}
env:
  NODE_OPTIONS: --max-old-space-size=4096
  EMPTY:
  URL: https://example.com/a#b
defaults: { run: { shell: bash } }

jobs:
  build:
    name: Build (${{ matrix.os }}, ${{ matrix.node }})
    runs-on: ${{ matrix.os }}
    if: github.event_name != 'schedule' &&
      !contains(github.event.head_commit.message, '[skip]')
    strategy:
      fail-fast: false
      matrix:
        os: [ubuntu-latest, windows-latest]
        node: [ 20, 22 ]
        include:
          - { os: ubuntu-latest, node: 24, experimental: true }
          - os: macos-latest
            node: 22
    services:
      db:
        image: postgres:16
        ports: ["5432:5432"]
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
    container:
      image: node:22
    steps:
    - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      with:
        fetch-depth: 0
    - name: 'It''s set up'
      uses: actions/setup-node@v4
      with: { node-version: '${{ matrix.node }}', cache: npm }
    - run: npm ci
    - name: Test
      id: test
      continue-on-error: false
      env:
        TOKEN: ${{ secrets.TOKEN }}
      run: |
        # continue-on-error: true
        if [ -n "$X" ]; then
          cat <<EOF
        a: "b
        EOF
        fi

        npm test -- --grep "a: b"

    - name: Report
      if: ${{ failure() && github.ref == 'refs/heads/main' }}
      run: >
        echo "failed"
        | tee log

  call:
    needs: build
    uses: ./.github/workflows/reusable.yml
    with:
      level: info
    secrets: inherit
  ci-result:
    name: CI result
    needs:
    - build
    - call
    if: always()
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - run: ./result.sh
'@
        Get-SfTestContinue $text | Should -BeExactly 'known: '
        Get-SfTestContinue $text.Replace('continue-on-error: false', 'continue-on-error: true') | Should -BeExactly 'known: build'
        $tree = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Read-SfWorkflowYaml -Text $t }
        $jobs = ($tree.Root.Pairs | Where-Object Key -CEQ 'jobs').Value
        $steps = (($jobs.Pairs | Where-Object Key -CEQ 'build').Value.Pairs | Where-Object Key -CEQ 'steps').Value.Items
        # The whole text of a run block, for a check of what a step runs.
        $run = ($steps[3].Pairs | Where-Object Key -CEQ 'run').Value
        $run.Style | Should -BeExactly 'block'
        $run.Value | Should -BeExactly ("# continue-on-error: true`nif [ -n `"`$X`" ]; then`n  cat <<EOF`na: `"b`nEOF`nfi`n`nnpm test -- --grep `"a: b`"")
        ($steps[1].Pairs | Where-Object Key -CEQ 'name').Value.Value | Should -BeExactly "It's set up"
    }

    It 'reads a text that starts with a byte order mark' {
        Get-SfTestContinue ([string][char]0xFEFF + (New-SfTestWorkflow -Step '        continue-on-error: true')) | Should -BeExactly 'known: tests'
    }

    It 'says the jobs and what to do in one text, and nothing when no job has it' {
        $say = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) (Get-SfWorkflowContinueOnError -Path 'ci.yml' -Read (Read-SfWorkflowJobs -Text $t)).Sentence } }
        & $say (New-SfTestWorkflow) | Should -BeNullOrEmpty
        & $say (New-SfTestWorkflow -Job '    continue-on-error: true') | Should -BeExactly 'These jobs in ci.yml have continue-on-error, on the job or on a step: tests. CI result can then pass when a test fails, and the guard refuses each merge. Remove continue-on-error, or set it to false.'
        & $say (New-SfTestWorkflow -Step "        shell: `"a`" b") | Should -BeExactly 'Not known: the factory cannot read if a job in ci.yml has continue-on-error: line 15 has text after a quoted value. The guard then refuses each merge.'
    }
}
