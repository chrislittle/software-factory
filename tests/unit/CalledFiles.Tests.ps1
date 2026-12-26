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
        <#
            Passing answers with this CI on main and on the head, and with
            files at the head commit only. A file whose value is bytes has
            these bytes. -Modes: path -> the mode of the entry in its git
            tree, also for a path that is no file here (a link to a folder).
        #>
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{}, [hashtable]$Modes = @{})
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.ciMain] = New-SfTestContent -Path $script:ciPath -Text $Ci
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text $Ci
        foreach ($name in $Files.Keys) { $answers["$script:repo/contents/${name}?ref=$script:head"] = New-SfTestContent -Path $name -Text $(if ($Files[$name] -is [byte[]]) { '' } else { $Files[$name] }) }
        foreach ($name in @($Files.Keys | Where-Object { $Files[$_] -is [byte[]] })) { $answers["$script:repo/contents/${name}?ref=$script:head"].content = [System.Convert]::ToBase64String($Files[$name]) }
        # The git tree of the root and of each folder, as GitHub lists it: one
        # folder, with no file of a folder below it.
        $trees = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
        $trees[''] = [System.Collections.Generic.SortedDictionary[string, string]]::new([System.StringComparer]::Ordinal)
        foreach ($name in @(@($Files.Keys) + @($Modes.Keys))) {
            $parts = $name.Split('/')
            $folder = ''
            for ($i = 0; $i -lt $parts.Count - 1; $i++) {
                $child = if ($folder) { "$folder/$($parts[$i])" } else { $parts[$i] }
                if (-not $trees[$folder].ContainsKey($parts[$i])) { $trees[$folder][$parts[$i]] = '040000' }
                if (-not $trees.ContainsKey($child)) { $trees[$child] = [System.Collections.Generic.SortedDictionary[string, string]]::new([System.StringComparer]::Ordinal) }
                $folder = $child
            }
            $trees[$folder][$parts[-1]] = if ($Modes.ContainsKey($name)) { $Modes[$name] } else { '100644' }
        }
        $answers["$script:repo/git/commits/$script:head"] = @{ sha = $script:head; tree = @{ sha = (Get-SfTestTreeId '') } }
        foreach ($folder in $trees.Keys) {
            $answers["$script:repo/git/trees/$(Get-SfTestTreeId $folder)"] = @{ sha = (Get-SfTestTreeId $folder); truncated = $false; tree = @(foreach ($name in $trees[$folder].Keys) {
                        $mode = $trees[$folder][$name]
                        $full = if ($folder) { "$folder/$name" } else { $name }
                        @{ path = $name; mode = $mode; type = @{ '040000' = 'tree'; '160000' = 'commit' }[$mode] ?? 'blob'; sha = (Get-SfTestTreeId $full) }
                    }) }
        }
        $answers
    }
    function Get-SfTestTreeId {
        <# An object id for a path. The table keeps the path of each id, for Get-SfTestReads. #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
        $id = [System.Convert]::ToHexString([System.Security.Cryptography.SHA1]::HashData([System.Text.Encoding]::UTF8.GetBytes("tree $Path"))).ToLowerInvariant()
        $script:treeName[$id] = $Path
        $id
    }
    $script:treeName = @{}
    function Get-SfTestGuardText {
        <# The whole answer of the guard on answers: "allow", or each reason as "outcome: text". No reason of another check is allowed. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $Answers)
        if ($decision.decision -ceq 'allow') { @($decision.reasons).Count | Should -Be 0; return 'allow' }
        @($decision.reasons | Where-Object check -NE 'ciResult').Count | Should -Be 0
        @($decision.reasons | ForEach-Object { "$($_.outcome): $($_.text)" }) -join ' | '
    }
    function Get-SfTestAnswer {
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{}, [hashtable]$Modes = @{})
        Get-SfTestGuardText (Get-SfTestAnswers -Ci $Ci -Files $Files -Modes $Modes)
    }
    function Get-SfTestSoft {
        <# What the guard says for these places with continue-on-error. #>
        param([Parameter(Mandatory)][string]$Places)
        "refused: CI result: these places in files that the CI workflow calls on the head commit have continue-on-error: $Places. A test can fail there, and CI result still passes. Remove continue-on-error, or set it to false."
    }
    function Get-SfTestAttribute {
        <# What the guard says when this .gitattributes file can change the action. #>
        param([Parameter(Mandatory)][string]$File)
        "${script:lead}The job tests of .github/workflows/ci.yml uses an action, and the factory cannot prove that a line of $File does not change it. Remove that line, or use a pattern like *.png or /docs with no match in the action's path.$script:see"
    }
    function Get-SfTestNotRead {
        <# What the guard says when this .gitattributes file was not read. #>
        param([Parameter(Mandatory)][string]$File)
        "${script:lead}The job tests of .github/workflows/ci.yml uses an action, and the factory could not read $File. Make sure that it is UTF-8 text with no control character, and 50000 characters or less, and then try again.$script:see"
    }
    function Get-SfTestLink {
        <# What the guard says when this path is a link. #>
        param([Parameter(Mandatory)][string]$File)
        "${script:lead}The job tests of .github/workflows/ci.yml uses an action, and $File is a symbolic link or a submodule. Keep the file or the folder itself at that path.$script:see"
    }
    function Get-SfTestReads {
        <# The reads of the last proof for the called files, in their order: commit, tree:<folder>, or the path of a file. #>
        foreach ($key in @($script:calls | ForEach-Object Key)) {
            if ($key -like "*/contents/*?ref=$script:head" -and $key -cne $script:keys.ciHead) { $key.Substring("$script:repo/contents/".Length).Split('?')[0] }
            elseif ($key -like '*/git/commits/*') { 'commit' }
            elseif ($key -like '*/git/trees/*') { "tree:$($script:treeName[$key.Split('/')[-1]])" }
        }
    }
    function Get-SfTestWalk {
        <# Read-SfCalledFile on texts, with no GitHub: each problem as "why file job step called", then each soft place. #>
        param([Parameter(Mandatory)][string]$Ci, [hashtable]$Files = @{}, [string[]]$Links = @())
        InModuleScope SoftwareFactory -Parameters @{ ci = $Ci; files = $Files; links = $Links } {
            param($ci, $files, $links)
            $target = @{ repository = 'contoso/factory-sandbox'; paths = @($files.Keys); files = $files; links = $links }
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

    It 'a CI workflow with calls that are clean gets an allow, and takes one read for a workflow, and for an action the commit, each folder and the file' {
        $ci = New-SfTestCi -Job '    uses: ./.github/workflows/tests.yml'
        $files = @{
            '.github/workflows/tests.yml'    = New-SfTestCalled '      - uses: $/.github/actions/unit'
            '.github/actions/unit/action.yml' = New-SfTestAction
        }
        Get-SfTestAnswer $ci $files | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Be @('.github/workflows/tests.yml', 'commit', 'tree:', 'tree:.github', 'tree:.github/actions', 'tree:.github/actions/unit', '.github/actions/unit/action.yml')
        $script:calls.Count | Should -Be 27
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
        Get-SfTestReads | Should -Be @('commit', 'tree:', 'tree:a', 'a/action.yml')
    }

    It 'reads the commit, each folder and each .gitattributes file one time for all actions of a proof' {
        $ci = New-SfTestCi '      - uses: $/.github/actions/unit', '      - uses: $/.github/actions/lint'
        $files = @{
            '.gitattributes'                  = "* text=auto`n"
            '.github/actions/.gitattributes'  = "*.sh text eol=lf`n"
            '.github/actions/unit/action.yml' = New-SfTestAction
            '.github/actions/lint/action.yml' = New-SfTestAction
        }
        Get-SfTestAnswer $ci $files | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Be @('commit', 'tree:', 'tree:.github', 'tree:.github/actions', 'tree:.github/actions/unit', '.gitattributes', '.github/actions/.gitattributes', '.github/actions/unit/action.yml', 'tree:.github/actions/lint', '.github/actions/lint/action.yml')
        # The number that the design gives: 7 with one .gitattributes file, and 2 for the second action.
        $files.Remove('.github/actions/.gitattributes')
        $null = Get-SfTestAnswer $ci $files
        @(Get-SfTestReads).Count | Should -Be 9
        $null = Get-SfTestAnswer (New-SfTestCi '      - uses: $/.github/actions/unit') $files
        @(Get-SfTestReads).Count | Should -Be 7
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
        @{ Case = 'the commit'; Commit = @{ __status = 500 } }
        @{ Case = 'the commit, with HTTP 404'; Commit = @{ __status = 404 } }
        @{ Case = 'a commit with no tree id'; Commit = @{ tree = @{} } }
        @{ Case = 'the tree of the root'; Tree = ''; Value = @{ __status = 500 } }
        @{ Case = 'the tree of the folder'; Tree = 'a'; Value = @{ __status = 500 } }
        @{ Case = 'the tree of the folder, with HTTP 404'; Tree = 'a'; Value = @{ __status = 404 } }
        @{ Case = 'the file'; Key = 'a/action.yml'; Value = @{ __status = 500 } }
        @{ Case = 'the file, with HTTP 404, and its folder has it'; Key = 'a/action.yml'; Value = @{ __status = 404 } }
        @{ Case = 'a file with no text'; Key = 'a/action.yml'; Value = @{ type = 'submodule'; path = 'a/action.yml' } }
        @{ Case = 'a tree that is cut short'; Tree = 'a'; Change = { param($t) $t.truncated = $true } }
        @{ Case = 'a tree that does not say if it is whole'; Tree = 'a'; Change = { param($t) $t.Remove('truncated') } }
        @{ Case = 'a tree whose truncated is a text'; Tree = 'a'; Change = { param($t) $t.truncated = 'false' } }
        @{ Case = 'an answer with no list'; Tree = 'a'; Change = { param($t) $t.Remove('tree') } }
        @{ Case = 'an entry with no path'; Tree = 'a'; Change = { param($t) $t.tree += @{ mode = '100644'; type = 'blob'; sha = 'a' * 40 } } }
        @{ Case = 'an entry with no mode'; Tree = 'a'; Change = { param($t) $t.tree += @{ path = 'x'; type = 'blob'; sha = 'a' * 40 } } }
        @{ Case = 'an entry with no id'; Tree = 'a'; Change = { param($t) $t.tree += @{ path = 'x'; mode = '100644'; type = 'blob' } } }
        @{ Case = 'an action file with a mode that Git does not write'; Tree = 'a'; Change = { param($t) $t.tree[0].mode = '100600' } }
    ) {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a', '      - uses: $/b') -Files @{ 'a/action.yml' = (New-SfTestAction); 'b/action.yml' = (New-SfTestAction) }
        if ($Key) { $answers["$script:repo/contents/${Key}?ref=$script:head"] = $Value }
        elseif ($Commit) { $answers["$script:repo/git/commits/$script:head"] = $Commit }
        else {
            $treeKey = "$script:repo/git/trees/$(Get-SfTestTreeId $Tree)"
            $answers[$treeKey] | Should -Not -BeNullOrEmpty
            if ($Change) { & $Change $answers[$treeKey] } else { $answers[$treeKey] = $Value }
        }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a, and GitHub did not give that file. Make sure that it is a text file, and then try again.$script:see"
        Get-SfTestReads | Should -Not -Contain 'tree:b'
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
        @(Get-SfTestReads).Count | Should -Be 42 -Because 'the commit, the root, and for each action its folder and its file'
        Get-SfTestAnswer (New-SfTestCi ($steps + '      - uses: $/a21')) $files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses a21, and the factory stopped there. It follows at most 20 files, 10 levels and 200000 characters, with actions in 50 folders. Call fewer or smaller files.$script:see"
        @(Get-SfTestReads).Count | Should -Be 42
    }

    It 'reads 50 folders and 50 .gitattributes files for all actions together, and stops before it reads one folder more' {
        # The root and 49 folders on the path of the first action.
        $deep = @(1..49 | ForEach-Object { 'd' }) -join '/'
        $files = @{ "$deep/action.yml" = (New-SfTestAction); 'z/action.yml' = (New-SfTestAction); '.gitattributes' = "* text`n" }
        $at = ''
        foreach ($i in 1..49) { $at += 'd/'; $files["$at.gitattributes"] = "* text`n" }
        Get-SfTestAnswer (New-SfTestCi "      - uses: `$/$deep") $files | Should -BeExactly 'allow'
        @(Get-SfTestReads).Count | Should -Be 102 -Because '1 commit, 50 folders, 50 .gitattributes files and the action file'
        Get-SfTestAnswer (New-SfTestCi "      - uses: `$/$deep", '      - uses: $/z') $files | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses z, and the factory stopped there. It follows at most 20 files, 10 levels and 200000 characters, with actions in 50 folders. Call fewer or smaller files.$script:see"
        @(Get-SfTestReads).Count | Should -Be 102
    }

    It 'reads 50000 characters of all .gitattributes files together, and says Not known past that' {
        $line = "# $('x' * 997)`n"
        $line.Length | Should -Be 1000
        $files = @{ 'a/action.yml' = (New-SfTestAction); '.gitattributes' = ($line * 25); 'a/.gitattributes' = ($line * 25) }
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $files | Should -BeExactly 'allow'
        $files['a/.gitattributes'] += '#'
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $files | Should -BeExactly (Get-SfTestNotRead 'a/.gitattributes')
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
        # The clock is at 29 seconds until the file of a is read, and then at 30. The first question sets the end.
        $script:asked = 0
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:asked++; $script:start.AddSeconds($(if ($script:asked -eq 1) { 0 } elseif (@($script:calls | Where-Object Key -Like '*/contents/a/action.yml*').Count) { 30 } else { 29 })) }
        $script:ends = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName SoftwareFactory Set-SfGitHubDeadline { $script:ends.Add($Until) }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The factory stopped at the job tests of .github/workflows/ci.yml, because the work on the called files took more than 30 seconds. Call fewer files, and then try again.$script:see"
        Get-SfTestReads | Should -Be @('commit', 'tree:', 'tree:a', 'a/action.yml')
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
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:asked++; $script:start.AddSeconds($(if ($script:asked -eq 1) { 0 } elseif (@($script:calls | Where-Object Key -Like '*/contents/a/action.yml*').Count) { 30 } else { 29 })) }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The factory stopped at the job tests of .github/workflows/ci.yml, because the work on the called files took more than 30 seconds. Call fewer files, and then try again.$script:see"
    }

    It 'starts no read of an action after 30 seconds, whichever read comes next: <Last> is the last one' -ForEach @(
        @{ Last = 'commit'; Reads = 1 }, @{ Last = 'tree:'; Reads = 2 }, @{ Last = 'tree:a'; Reads = 3 }, @{ Last = '.gitattributes'; Reads = 4 }, @{ Last = 'a/.gitattributes'; Reads = 5 }
    ) {
        # Two jobs call the action: the first problem ends the walk.
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a').Replace('- run: ./lint.sh', '- uses: $/a') -Files @{ 'a/action.yml' = (New-SfTestAction); '.gitattributes' = '* text'; 'a/.gitattributes' = '* text' }
        $script:start = [DateTimeOffset]::new(2026, 12, 24, 0, 0, 0, [timespan]::Zero)
        $script:last = $Reads
        $script:asked = 0
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:asked++; $script:start.AddSeconds($(if ($script:asked -eq 1) { 0 } elseif (@(Get-SfTestReads).Count -ge $script:last) { 30 } else { 29 })) }
        Get-SfTestGuardText $answers | Should -BeExactly "${script:lead}The factory stopped at the job lint of .github/workflows/ci.yml, because the work on the called files took more than 30 seconds. Call fewer files, and then try again.$script:see"
        @(Get-SfTestReads)[-1] | Should -BeExactly $Last
        @(Get-SfTestReads).Count | Should -Be $Reads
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

Describe 'the called files: a .gitattributes file that can change an action' {
    # The guard reads the stored text. If GitHub gives the action to the
    # runner from a git archive, an attribute can change that text or leave the
    # file out. What git archive does was measured (design section 5). That
    # GitHub uses it is not verified (SF-CI-CALLED-FILES-SANDBOX-1).
    BeforeAll {
        # The attack: a comment in the stored text, and a key after export-subst.
        $script:hidden = New-SfTestAction '    - run: ./test.sh', '      shell: bash', '# $Format:%n      continue-on-error: true$'
        $script:unitCi = New-SfTestCi '      - uses: $/ci/unit'
        function Get-SfTestUnit {
            <# The guard on an action ci/unit with these .gitattributes files: folder with a / at its end -> text. #>
            param([Parameter(Mandatory)][hashtable]$Attributes, [hashtable]$Modes = @{}, [hashtable]$More = @{})
            $files = @{ 'ci/unit/action.yml' = $script:hidden }
            foreach ($name in $More.Keys) { $files[$name] = $More[$name] }
            foreach ($folder in $Attributes.Keys) { $files["$folder.gitattributes"] = $Attributes[$folder] }
            Get-SfTestAnswer $script:unitCi $files $Modes
        }
    }

    It 'the comment alone, with no .gitattributes file, stops nothing' {
        Get-SfTestUnit @{} | Should -BeExactly 'allow'
    }

    It 'is Not known, and the guard names the file: <Case>' -ForEach @(
        @{ Case = 'export-subst in the folder of the action'; In = 'ci/unit/'; Text = "action.yml export-subst`n" }
        @{ Case = 'export-subst in a folder above it'; In = 'ci/'; Text = "unit/action.yml export-subst`n" }
        @{ Case = 'export-subst in the root'; In = ''; Text = "*.yml export-subst`n" }
        @{ Case = 'a pattern with an octal escape'; In = ''; Text = "`"ci/unit/\141ction.yml`" export-subst`n" }
        @{ Case = 'an attribute with no space after the quote'; In = ''; Text = "`"ci/unit/action.yml`"export-subst`n" }
        @{ Case = 'a quote that does not end'; In = ''; Text = "`"x export-subst`n" }
        @{ Case = 'a quote with an escape that git does not know'; In = ''; Text = "`"x\q export-subst y=`" text`n" }
        @{ Case = 'a macro of the root'; In = ''; Text = "[attr]nice export-subst`n" }
        @{ Case = 'a macro that gives a safe name a new meaning'; In = ''; Text = "[attr]text export-subst`n*.yml text`n" }
        @{ Case = 'a macro in quotes'; In = ''; Text = "`"[attr]nice`" export-subst`n" }
        @{ Case = 'the use of a macro'; In = ''; Text = "[attr]nice text`n*.yml nice`n" }
        @{ Case = 'a line that ends in CRLF'; In = 'ci/unit/'; Text = "* text`r`naction.yml export-subst`r`n" }
        @{ Case = 'a CR as the space'; In = 'ci/unit/'; Text = "action.yml`rexport-subst`n" }
        @{ Case = 'a tab, and spaces before the pattern'; In = 'ci/unit/'; Text = "  `taction.yml`texport-subst" }
        @{ Case = 'the first line after a byte order mark'; In = 'ci/unit/'; Text = "$([char]0xFEFF)action.yml export-subst`n" }
        @{ Case = 'after a safe attribute'; In = 'ci/unit/'; Text = "action.yml text eol=lf export-subst`n" }
        @{ Case = 'after lines that are safe'; In = 'ci/unit/'; Text = "# a`n`n* text=auto`n*.png binary`n* export-subst`n" }
        @{ Case = 'a later line that takes it away'; In = 'ci/unit/'; Text = "*.yml export-subst`n*.yml -export-subst`n" }
        @{ Case = 'the name in another case'; In = 'ci/unit/'; Text = "*.yml Export-Subst`n" }
        @{ Case = 'a safe name in another case'; In = 'ci/unit/'; Text = "*.yml teXt`n" }
        @{ Case = 'the pattern in another case'; In = 'ci/unit/'; Text = "ACTION.YML export-subst`n" }
        @{ Case = 'export-ignore on the file'; In = 'ci/unit/'; Text = "action.yml export-ignore`n" }
        @{ Case = 'export-ignore on the other name of the file'; In = 'ci/unit/'; Text = "action.yaml export-ignore`n" }
        @{ Case = 'export-ignore on the folder'; In = ''; Text = "ci/unit export-ignore`n" }
        @{ Case = 'export-ignore on a folder above it'; In = ''; Text = "/ci/ export-ignore`n" }
        @{ Case = 'export-ignore on the name of a folder, with a / at its end'; In = ''; Text = "unit/ export-ignore`n" }
        @{ Case = 'export-ignore on the name of a folder'; In = 'ci/'; Text = "unit export-ignore`n" }
        @{ Case = 'export-ignore on all in a folder'; In = ''; Text = "ci/** export-ignore`n" }
        @{ Case = 'a pattern that starts with **'; In = ''; Text = "**/action.yml export-subst`n" }
        @{ Case = 'a pattern with ** in it'; In = ''; Text = "ci/**/action.yml export-subst`n" }
        @{ Case = 'a pattern with ?'; In = ''; Text = "?i/unit/action.ym? export-subst`n" }
        @{ Case = 'a pattern with a set'; In = ''; Text = "[c]i/unit/action.ym[l] export-subst`n" }
        @{ Case = 'a pattern with a backslash'; In = ''; Text = "ci/unit/\action.yml export-subst`n" }
        @{ Case = 'a pattern with a backslash and ! at its start'; In = ''; Text = "\!x export-subst`n" }
        @{ Case = 'a pattern with ! at its start'; In = ''; Text = "!x export-subst`n" }
        @{ Case = 'ident'; In = ''; Text = "*.yml ident`n" }
        @{ Case = 'a filter'; In = ''; Text = "*.yml filter=lfs`n" }
        @{ Case = 'working-tree-encoding'; In = ''; Text = "*.yml working-tree-encoding=UTF-7`n" }
        @{ Case = 'working-tree-encoding that is taken away'; In = ''; Text = "*.yml -working-tree-encoding`n" }
        @{ Case = 'an attribute that nobody knows'; In = ''; Text = "* something`n" }
        @{ Case = 'export-subst with a value'; In = ''; Text = "* export-subst=false`n" }
        @{ Case = 'another value of eol'; In = ''; Text = "* eol=cr`n" }
        @{ Case = 'eol with no value'; In = ''; Text = "* eol`n" }
        @{ Case = 'binary with a value'; In = ''; Text = "* binary=x`n" }
        @{ Case = 'a - and a value'; In = ''; Text = "* -text=x`n" }
        @{ Case = 'a safe name with a character that nobody sees'; In = ''; Text = "* text$([char]0x200B)`n" }
        @{ Case = 'linguist with no name after it'; In = ''; Text = "* linguist-`n" }
        @{ Case = 'the end of a line in U+2028'; In = ''; Text = "* text$([char]0x2028)`n" }
    ) {
        Get-SfTestUnit @{ $In = $Text } | Should -BeExactly (Get-SfTestAttribute "$In.gitattributes")
    }

    It 'the ordinary lines of a target still merge: <Case>' -ForEach @(
        @{ Case = 'the lines of the factory itself'; Text = "* text=auto eol=lf`n*.png binary`n*.jpg binary`n" }
        @{ Case = 'large files'; Text = "*.png filter=lfs diff=lfs merge=lfs -text`nmodels/** filter=lfs diff=lfs merge=lfs -text`n" }
        @{ Case = 'folders that an archive does not need'; Text = "/tests export-ignore`ndocs/** export-ignore`n/.gitattributes export-ignore`nexamples/ export-ignore`n" }
        @{ Case = 'a version file'; Text = "src/version.txt export-subst`nVERSION ident`n" }
        @{ Case = 'each safe attribute'; Text = "* text crlf eol=lf diff merge whitespace conflict-marker-size=9 delta linguist-vendored`n* text=auto crlf=input eol=crlf diff=csharp merge=union whitespace=cr-at-eol,tab-in-indent linguist-language=YAML`n* binary`n" }
        @{ Case = 'a - and a ! on each'; Text = "* -text -crlf -eol -binary -diff -merge -whitespace -conflict-marker-size -delta -linguist-detectable -export-subst -export-ignore -ident -filter`n* !text !crlf !eol !binary !diff !merge !whitespace !conflict-marker-size !delta !linguist-generated !export-subst !export-ignore !ident !filter`n" }
        @{ Case = 'comments and empty lines'; Text = "# * export-subst`n`n   # * export-subst`n`t`n#* export-subst`n" }
        @{ Case = 'a comment with a CR in it, as git reads it'; Text = "# a`r* export-subst`n" }
        @{ Case = 'a pattern with no attribute'; Text = "action.yml`n" }
        @{ Case = 'a pattern in quotes with safe attributes'; Text = "`"a file.txt`" text`n`"a \`"b\`".txt`" -diff`n" }
        @{ Case = 'a macro with safe attributes only'; Text = "[attr]lines text -diff`n" }
        @{ Case = 'CRLF line ends and a byte order mark'; Text = "$([char]0xFEFF)* text=auto`r`n* binary`r`n*`ttext`teol=lf`r`n" }
        @{ Case = 'an empty file'; Text = '' }
        @{ Case = 'a name that ends in the same letters'; Text = "myaction.yml export-ignore`nci/unit2 export-ignore`nxci/** export-ignore`nci/un/** export-ignore`n" }
    ) {
        Get-SfTestUnit @{ '' = $Text } | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Contain '.gitattributes' -Because 'the file was read'
    }

    It 'a file in a folder below the action, or beside its path, counts for nothing and is not read' {
        $bad = "* export-subst export-ignore`n"
        Get-SfTestUnit @{ 'ci/unit/x/' = $bad; 'ci/other/' = $bad; 'tests/' = $bad } | Should -BeExactly 'allow'
        Get-SfTestReads | Should -Be @('commit', 'tree:', 'tree:ci', 'tree:ci/unit', 'ci/unit/action.yml')
    }

    It 'a pattern is relative to the folder of its file' {
        Get-SfTestUnit @{ 'ci/' = "ci/unit/action.yml export-subst`n" } | Should -BeExactly 'allow'
        Get-SfTestUnit @{ 'ci/unit/' = "unit/** export-subst`n" } | Should -BeExactly 'allow'
        Get-SfTestUnit @{ 'ci/' = "/unit/** export-subst`n" } | Should -BeExactly (Get-SfTestAttribute 'ci/.gitattributes')
    }

    It 'holds for the action of the root, for action.yaml, and for an action that another file calls' {
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/') @{ 'action.yml' = $script:hidden; '.gitattributes' = 'action.yml export-subst' } | Should -BeExactly (Get-SfTestAttribute '.gitattributes')
        Get-SfTestAnswer $script:unitCi @{ 'ci/unit/action.yaml' = $script:hidden; '.gitattributes' = '*.yaml export-subst' } | Should -BeExactly (Get-SfTestAttribute '.gitattributes')
        $files = @{ '.github/workflows/t.yml' = (New-SfTestCalled '      - uses: $/a'); 'a/action.yml' = (New-SfTestAction '    - uses: $/b'); 'b/action.yml' = $script:hidden; 'b/.gitattributes' = '* export-subst' }
        Get-SfTestAnswer (New-SfTestCi -Job '    uses: ./.github/workflows/t.yml') $files | Should -BeExactly (Get-SfTestAttribute 'b/.gitattributes').Replace('The job tests of .github/workflows/ci.yml', 'Step 1 of a/action.yml')
    }

    It 'the calls of an action whose text is not proven are not followed, and the next action is' {
        $files = @{ 'a/action.yml' = (New-SfTestAction '    - uses: $/gone'); 'a/.gitattributes' = '* ident'; 'b/action.yml' = (New-SfTestAction '    - run: x', $script:soft) }
        $said = Get-SfTestAnswer (New-SfTestCi '      - uses: $/a', '      - uses: $/b') $files
        $said | Should -BeExactly "$(Get-SfTestSoft 'step 1 of b/action.yml') | $(Get-SfTestAttribute 'a/.gitattributes')"
    }

    It 'a .gitattributes file that nobody can read is Not known: <Case>' -ForEach @(
        @{ Case = 'a NUL'; Text = "# a$([char]0)`n" }
        @{ Case = 'a form feed'; Text = "* text$([char]12)`n" }
        @{ Case = 'a vertical tab'; Text = "* text$([char]11)`n" }
        @{ Case = 'a control character past U+0080'; Text = "* text$([char]0x85)`n" }
        @{ Case = 'DEL'; Text = "* text$([char]127)`n" }
        @{ Case = 'bytes that are not UTF-8'; Text = [byte[]](0x2A, 0x20, 0xFF, 0x0A) }
        @{ Case = 'UTF-16'; Text = [byte[]](0xFF, 0xFE, 0x2A, 0x00, 0x20, 0x00) }
    ) {
        Get-SfTestUnit @{ 'ci/' = $Text } | Should -BeExactly (Get-SfTestNotRead 'ci/.gitattributes')
    }

    It 'a .gitattributes file that GitHub did not give is Not known, and then no more reads: <Case>' -ForEach @(
        @{ Case = 'HTTP 500'; Value = @{ __status = 500 } }
        @{ Case = 'HTTP 404, and its folder has it'; Value = @{ __status = 404 } }
        @{ Case = 'an answer that is no file'; Value = @{ type = 'symlink' } }
    ) {
        $answers = Get-SfTestAnswers -Ci (New-SfTestCi '      - uses: $/a', '      - uses: $/b') -Files @{ 'a/action.yml' = (New-SfTestAction); 'a/.gitattributes' = '* text'; 'b/action.yml' = (New-SfTestAction) }
        $answers["$script:repo/contents/a/.gitattributes?ref=$script:head"] = $Value
        Get-SfTestGuardText $answers | Should -BeExactly (Get-SfTestNotRead 'a/.gitattributes')
        @(Get-SfTestReads)[-1] | Should -BeExactly 'a/.gitattributes'
    }

    It 'a .gitattributes that is a folder, or has a mode that Git does not write, is Not known: <_>' -ForEach @('040000', '100600') {
        Get-SfTestUnit @{ 'ci/' = '* text' } -Modes @{ 'ci/.gitattributes' = $_ } | Should -BeExactly (Get-SfTestNotRead 'ci/.gitattributes')
    }

    It 'a link is Not known, also when the contents interface gives the text of its target: <Path>, mode <Mode>' -ForEach @(
        foreach ($mode in '120000', '160000') { foreach ($path in 'ci', 'ci/unit', 'ci/unit/action.yml', '.gitattributes', 'ci/unit/.gitattributes') { @{ Path = $path; Mode = $mode } } }
    ) {
        Get-SfTestUnit @{ '' = '* text'; 'ci/unit/' = '* text' } -Modes @{ $Path = $Mode } | Should -BeExactly (Get-SfTestLink $Path)
    }

    It 'a program file is a file, and a link beside the path is nothing' {
        Get-SfTestUnit @{ '' = '* text' } -Modes @{ 'ci/unit/action.yml' = '100755'; '.gitattributes' = '100755'; 'ci/unit/run' = '120000'; 'other' = '160000' } | Should -BeExactly 'allow'
    }

    It 'a file where a folder must be, and a folder where the file must be, is not there: <Path>' -ForEach @(@{ Path = 'ci/unit'; Mode = '100644' }, @{ Path = 'ci/unit/action.yml'; Mode = '040000' }) {
        Get-SfTestUnit @{} -Modes @{ $Path = $Mode } | Should -BeExactly "${script:lead}The job tests of .github/workflows/ci.yml uses ci/unit, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path.$script:see"
    }

    It 'a name of a folder or of .gitattributes that only looks the same is another name: <Case>' -ForEach @(
        @{ Case = 'a folder in another case'; Files = @{ 'A/action.yml' = 'x' } }
        @{ Case = 'a folder with a character that nobody sees'; Files = @{ "a$([char]0x200B)/action.yml" = 'x' } }
    ) {
        Get-SfTestAnswer (New-SfTestCi '      - uses: $/a') $Files | Should -BeLike "${script:lead}The job tests of .github/workflows/ci.yml uses a, and the repository does not have it*"
    }

    It 'the readiness check and Your actions say the same thing: <Case>' -ForEach @(
        @{ Case = 'an attribute'; Files = @{ 'ci/.gitattributes' = 'unit export-ignore' }; Links = @(); Want = 'attributes .github/workflows/ci.yml tests  ci/.gitattributes' }
        @{ Case = 'an attribute of the root'; Files = @{ '.gitattributes' = '* ident' }; Links = @(); Want = 'attributes .github/workflows/ci.yml tests  .gitattributes' }
        @{ Case = 'a file with no text'; Files = @{ '.gitattributes' = $null }; Links = @(); Want = 'attributesNotRead .github/workflows/ci.yml tests  .gitattributes' }
        @{ Case = 'the mark that the bootstrap gives for bytes that are not UTF-8'; Files = @{ '.gitattributes' = "# $([char]0xFFFD)" }; Links = @(); Want = 'attributesNotRead .github/workflows/ci.yml tests  .gitattributes' }
        @{ Case = 'a control character'; Files = @{ '.gitattributes' = "#$([char]1)" }; Links = @(); Want = 'attributesNotRead .github/workflows/ci.yml tests  .gitattributes' }
        @{ Case = 'a linked folder'; Files = @{}; Links = @('ci'); Want = 'link .github/workflows/ci.yml tests  ci' }
        @{ Case = 'a linked action'; Files = @{}; Links = @('ci/unit/action.yml'); Want = 'link .github/workflows/ci.yml tests  ci/unit/action.yml' }
        @{ Case = 'a linked .gitattributes'; Files = @{ 'ci/.gitattributes' = '* text' }; Links = @('ci/.gitattributes'); Want = 'link .github/workflows/ci.yml tests  ci/.gitattributes' }
        @{ Case = 'a link beside the path'; Files = @{ '.gitattributes' = '* text' }; Links = @('CI', 'ci/unit/run'); Want = $null }
        @{ Case = 'a folder with the name .gitattributes'; Files = @{ 'ci/.gitattributes/x' = 'a' }; Links = @(); Want = 'attributesNotRead .github/workflows/ci.yml tests  ci/.gitattributes' }
        @{ Case = 'such a folder that holds only a submodule'; Files = @{}; Links = @('.gitattributes/x'); Want = 'attributesNotRead .github/workflows/ci.yml tests  .gitattributes' }
        @{ Case = 'such a folder in another case, or beside the path'; Files = @{ 'ci/.GitAttributes/x' = 'a'; 'docs/.gitattributes/x' = 'a'; 'ci/.gitattributes2/x' = 'a' }; Links = @(); Want = $null }
    ) {
        $all = @{ 'ci/unit/action.yml' = $script:hidden } + $Files
        Get-SfTestWalk $script:unitCi $all $Links | Should -BeExactly $Want
    }

    It 'the paths and the links of a source are read one time, for all of its actions' {
        # 3000 paths, 50 folders below one folder, and 20 actions. After the
        # first action the lists are taken away: each other answer comes from
        # the sets, and it is the answer of a source that nobody asked before.
        InModuleScope SoftwareFactory {
            $files = [hashtable]::new([System.StringComparer]::Ordinal)
            foreach ($i in 1..20) { $files["ci/a$i/action.yml"] = 'x' }
            $files['ci/.gitattributes'] = '* text'
            $paths = @($files.Keys) + @(foreach ($i in 1..3000) { "src/f$($i % 50)/$i.txt" }) + 'ci/a3/ACTION.yml' + 'ci/a4/action.yaml' + "ci/a5/action.y$([char]0x200B)ml" + 'ci/a6/.gitattributes/x' + 'CI/A21/action.yml' + 'ci/a11/.gitattributes/x/y' + 'ci/a12/.GITATTRIBUTES'
            $links = @('ci/a7', 'ci/a8/action.yml', 'ci/a9/.gitattributes', 'ci/a10/.gitattributes/x')
            $new = { [pscustomobject]@{ From = 'target'; Until = $null; Index = $null; Paths = $paths; Links = $links; Files = $files } }
            $answer = { param($source, $path) $one = Get-SfTargetCalledText -Source $source -Kind action -Path $path; "$path $($one.State) $($one.Called)" }
            $source = & $new
            & $answer $source 'ci/a1' | Should -BeExactly 'ci/a1 read '
            $source.Paths = @(); $source.Links = @()
            $got = @(foreach ($i in 2..22) { & $answer $source "ci/a$i" })
            $got[0..10] | Should -BeExactly @('ci/a2 read ', 'ci/a3 twoFiles ', 'ci/a4 twoFiles ', 'ci/a5 twoFiles ', 'ci/a6 attributesNotRead ci/a6/.gitattributes', 'ci/a7 link ci/a7', 'ci/a8 link ci/a8/action.yml', 'ci/a9 link ci/a9/.gitattributes', 'ci/a10 attributesNotRead ci/a10/.gitattributes', 'ci/a11 attributesNotRead ci/a11/.gitattributes', 'ci/a12 read ')
            $got[-2..-1] | Should -BeExactly @('ci/a21 notThere ', 'ci/a22 notThere ')
            $got | Should -BeExactly @(foreach ($i in 2..22) { & $answer (& $new) "ci/a$i" })
        }
    }

    It 'a target that does not say which paths are links is Not known' {
        InModuleScope SoftwareFactory { (Get-SfTargetCalledText -Kind action -Path 'a' -Source ([pscustomobject]@{ Index = $null; Paths = @('a/action.yml'); Links = $null; Files = @{ 'a/action.yml' = 'x' } })).State } | Should -BeExactly 'notRead'
    }

    It 'the bootstrap reads each .gitattributes file on the path one time, and no other one' {
        $script:asked = [System.Collections.Generic.List[string]]::new()
        $script:texts = @{ 'ci/unit/action.yml' = (New-SfTestAction); 'ci/lint/action.yml' = (New-SfTestAction); '.gitattributes' = '* text'; 'ci/.gitattributes' = '* text' }
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { $script:asked.Add($Path); $script:texts[$Path] }
        InModuleScope SoftwareFactory -Parameters @{ ci = (New-SfTestCi '      - uses: $/ci/unit', '      - uses: $/ci/lint') } {
            param($ci)
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.gitattributes', '.github/workflows/ci.yml', 'ci/.gitattributes', 'ci/lint/action.yml', 'ci/unit/action.yml', 'docs/.gitattributes') -Links @() -Files @{ '.github/workflows/ci.yml' = $ci }
        }
        ($script:asked | Sort-Object) -join ' ' | Should -BeExactly '.gitattributes ci/.gitattributes ci/lint/action.yml ci/unit/action.yml'
    }
}

Describe 'the called files: the advice for a .gitattributes line works' {
    BeforeAll {
        function Get-SfTestAdvice {
            <# The guard on a root .gitattributes with this text, for an action in this folder. #>
            param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [string]$Folder = 'ci/unit')
            Get-SfTestAnswer (New-SfTestCi "      - uses: `$/$Folder") @{ "$Folder/action.yml" = (New-SfTestAction); '.gitattributes' = $Text }
        }
        # The patterns come from the words of the guard, so other words are tested too.
        $script:reason = Get-SfTestAdvice "* ident`n"
        $script:advised = @([regex]::Match($script:reason, 'use a pattern like (?<a>\S+) or (?<b>\S+) with no match').Groups['a', 'b'] | ForEach-Object Value)
    }

    It 'the guard then allows: <Line>' -ForEach @(
        # The first four cannot change the action, and the factory cannot prove it.
        @{ Line = '*.[pP][nN][gG] filter=lfs' }, @{ Line = '*.log* export-ignore' }, @{ Line = '"a b.png" filter=lfs' }, @{ Line = 'x?.png filter=lfs' }
        @{ Line = 'action.yml export-subst' }, @{ Line = '* ident' }, @{ Line = '/ci export-ignore' }
    ) {
        $script:advised.Count | Should -Be 2
        Get-SfTestAdvice "* text`n$Line`n" | Should -BeExactly $script:reason
        Get-SfTestAdvice "* text`n" | Should -BeExactly 'allow' -Because 'the line was removed'
        foreach ($pattern in $script:advised) { Get-SfTestAdvice "* text`n$pattern $(@($Line -split ' ')[-1])`n" | Should -BeExactly 'allow' -Because $pattern }
    }

    It 'a macro line can only be removed, and the lines that used it take its attributes' {
        Get-SfTestAdvice "[attr]lfs filter=lfs -text`n*.png lfs`n" | Should -BeExactly $script:reason
        Get-SfTestAdvice "*.png filter=lfs -text`n" | Should -BeExactly 'allow'
    }

    It 'the example of the guide for an action in .github: the line is Not known, and each way out is not' {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/agent-guide.md'))
        $said = [regex]::Match($guide, 'For example, `(?<bad>[^`]+)` is Not known when an action is in `(?<folder>[^`]+)`\. Write `(?<good>[^`]+)` and a line for each other folder there, or move the action to `(?<moved>[^`]+)`\.')
        $said.Success | Should -BeTrue
        $bad = $said.Groups['bad'].Value
        $bad | Should -BeExactly '/.github export-ignore'
        Get-SfTestAdvice "$bad`n" $said.Groups['folder'].Value | Should -BeExactly $script:reason
        Get-SfTestAdvice "$($said.Groups['good'].Value)`n" $said.Groups['folder'].Value | Should -BeExactly 'allow'
        Get-SfTestAdvice "$bad`n" $said.Groups['moved'].Value | Should -BeExactly 'allow'
    }
}

Describe 'the called files: two names that differ only in case are two files' {
    # A Git tree can hold both. A PowerShell table @{} holds one of them, so
    # the text of one file stood for the other, and the read had no end
    # (found by the independent review).
    BeforeAll {
        function New-SfTestCaseTable {
            <# A table that sees case, from path, text, path, text. #>
            param([Parameter(ValueFromRemainingArguments)][AllowNull()][object[]]$Pairs)
            $table = [hashtable]::new([System.StringComparer]::Ordinal)
            for ($i = 0; $i -lt $Pairs.Count; $i += 2) { $table[[string]$Pairs[$i]] = $Pairs[$i + 1] }
            $table
        }
        function Read-SfTestTarget {
            <# Read-SfBootstrapTarget on these files. The reader of a text throws after -Most reads, so a loop with no end fails and does not hang. #>
            param([Parameter(Mandatory)][hashtable]$Files, [int]$Most = 12)
            $script:asked = [System.Collections.Generic.List[string]]::new()
            $script:texts = $Files
            $script:most = $Most
            Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText {
                $script:asked.Add($Path)
                if ($script:asked.Count -gt $script:most) { throw "too many reads: $($script:asked -join ' ')" }
                $script:texts[$Path]
            }
            InModuleScope SoftwareFactory -Parameters @{ names = @($Files.Keys | Sort-Object -CaseSensitive) } {
                param($names)
                $script:testNames = $names
                Mock Invoke-SfGitHubRest {
                    if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                    if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                    if ($Path -like '*/git/trees/*') { return @{ truncated = $false; tree = @(foreach ($name in $script:testNames) { @{ path = $name; mode = '100644'; type = 'blob'; sha = (Get-SfGitBlobId -Text $name) } }) } }
                    if ($Path -like '*/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                    @()
                }
                Read-SfBootstrapTarget -Repository 'contoso/app'
            }
        }
        function Get-SfTestTargetPlan {
            param([Parameter(Mandatory)]$Target)
            InModuleScope SoftwareFactory -Parameters @{ target = $Target } { param($target) Get-SfCiPlan -Target $target }
        }
        function Get-SfTestReadyLine {
            param([Parameter(Mandatory)]$Target)
            InModuleScope SoftwareFactory -Parameters @{ target = $Target } { param($target) @(Get-SfFactoryReadiness -Target $target) } | Where-Object Check -EQ 'CI result job'
        }
    }

    It 'the read ends, and the bad .gitattributes file counts for its own action: <Bad>' -ForEach @(@{ Bad = 'tools/b'; Good = 'Tools/a' }, @{ Bad = 'Tools/a'; Good = 'tools/b' }) {
        $files = New-SfTestCaseTable '.github/workflows/ci.yml' (New-SfTestCi '      - uses: $/Tools/a', '      - uses: $/tools/b') 'Tools/a/action.yml' (New-SfTestAction) 'tools/b/action.yml' (New-SfTestAction) 'Tools/.gitattributes' "* text`n" 'tools/.gitattributes' "* text`n"
        $badFile = "$($Bad.Split('/')[0])/.gitattributes"
        $files[$badFile] = "* export-subst`n"
        $target = Read-SfTestTarget $files
        @($target.files.Keys).Count | Should -Be 5
        foreach ($name in $files.Keys) { $target.files[$name] | Should -BeExactly $files[$name] -Because $name }
        $script:asked.Count | Should -Be 5 -Because 'each file is read one time'
        $plan = Get-SfTestTargetPlan $target
        $plan.State | Should -BeExactly 'present-not-known'
        $plan.Sentence.Contains("cannot prove that a line of $badFile does not change it.") | Should -BeTrue -Because $plan.Sentence
        # With two good files the same target is complete.
        $files[$badFile] = "* text`n"
        (Get-SfTestTargetPlan (Read-SfTestTarget $files)).State | Should -BeExactly 'present-complete'
    }

    It 'ci.yml and CI.yml keep their own texts, and the plan and the readiness check say what each one has' {
        $good = New-SfTestCi
        $other = "on: push`njobs:`n  a:`n    runs-on: x`n"
        foreach ($names in @('.github/workflows/ci.yml', '.github/workflows/CI.yml'), @('.github/workflows/CI.yml', '.github/workflows/ci.yml')) {
            $target = Read-SfTestTarget (New-SfTestCaseTable $names[0] $good $names[1] $other)
            $target.files[$names[0]] | Should -BeExactly $good
            $target.files[$names[1]] | Should -BeExactly $other
            $plan = Get-SfTestTargetPlan $target
            "$($plan.State) $($plan.Workflow)" | Should -BeExactly "present-complete $($names[0])"
            (Get-SfTestReadyLine $target).Result | Should -BeExactly 'Passed'
        }
        # The job in both files is wrong, and each file is named.
        $target = Read-SfTestTarget (New-SfTestCaseTable $names[0] $good $names[1] $good)
        $plan = Get-SfTestTargetPlan $target
        $plan.State | Should -BeExactly 'present-incomplete'
        $plan.Sentence | Should -MatchExactly 'These workflows each have a job CI result: (?:\.github/workflows/ci\.yml, \.github/workflows/CI\.yml|\.github/workflows/CI\.yml, \.github/workflows/ci\.yml)\.'
        (Get-SfTestReadyLine $target).Result | Should -BeExactly 'Missing'
    }

    It 'a folder with the name .gitattributes is Not known, and the bootstrap does not ask for its text' {
        $target = Read-SfTestTarget (New-SfTestCaseTable '.github/workflows/ci.yml' (New-SfTestCi '      - uses: $/a') 'a/action.yml' (New-SfTestAction) 'a/.gitattributes/x' 'y')
        $script:asked | Should -Be @('.github/workflows/ci.yml')
        $plan = Get-SfTestTargetPlan $target
        $plan.State | Should -BeExactly 'present-not-known'
        $plan.Sentence.Contains('the factory could not read a/.gitattributes.') | Should -BeTrue -Because $plan.Sentence
    }

    It 'the files of the module copy keep their own blob ids' {
        $target = Read-SfTestTarget (New-SfTestCaseTable '.factory/module/a.ps1' 'x' '.factory/module/A.ps1' 'y')
        $target.blobs['.factory/module/a.ps1'] | Should -Not -BeNullOrEmpty
        $target.blobs['.factory/module/A.ps1'] | Should -Not -BeNullOrEmpty
        $target.blobs['.factory/module/a.ps1'] | Should -Not -BeExactly $target.blobs['.factory/module/A.ps1']
    }

    It 'the read of one called file has a limit of turns, and then it is Not known: <Case>' -ForEach @(
        # A table that ignores case, as before, and an answer that names a new file each time.
        @{ Case = 'a table that ignores case'; Names = $false; Want = 'attributesNotRead' }
        @{ Case = 'an answer that never ends'; Names = $true; Want = 'notRead' }
    ) {
        $script:asked = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText {
            $script:asked.Add($Path)
            if ($script:asked.Count -gt 12) { throw 'the loop has no end' }
            '* text'
        }
        if ($Names) { Mock -ModuleName SoftwareFactory Get-SfTargetCalledText { [pscustomobject]@{ State = 'notRead'; File = "f$($Source.Files.Count)" } } }
        $state = InModuleScope SoftwareFactory {
            $source = [pscustomobject]@{ From = 'bootstrap'; Repository = 'contoso/x'; Commit = 'abc'; Index = $null; Paths = @('TOOLS/.gitattributes', 'tools/.gitattributes', 'tools/b/action.yml'); Links = @(); Files = @{ 'TOOLS/.gitattributes' = '* text' } }
            (Read-SfBootstrapCalledText -Source $source -Kind action -Path 'tools/b').State
        }
        $state | Should -BeExactly $Want
        # The root, tools and tools/b, and the action file.
        $script:asked.Count | Should -Be 4
    }
}

Describe 'the called files: which attribute line can change an action' {
    It 'every pattern that git matches is one that the rule does not leave out: <Pattern>' -ForEach @(
        # What git archive did with each of these was measured (design section 5).
        foreach ($pattern in 'action.yml', '*', '**', '/ci', 'ci/', 'ci/unit', '/ci/unit/', 'ci/*', '**/unit', '*/unit', 'c*/unit/*.yml', '*n.yml', 'unit', 'u*', 'ci/unit/a*n.y*l', 'CI/**', 'unit/', 'CI/UNIT/ACTION.YML', 'CI/UNIT/ACTION.YAML') { @{ Pattern = $pattern } }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ p1 = $Pattern } { param($p1) Test-SfAttributePatternApart -Pattern $p1 -Folder 'ci/unit' } | Should -BeFalse
    }

    It 'leaves out a pattern only for one of the two facts: <Pattern>' -ForEach @(
        foreach ($pattern in '*.png', 'tests', '/tests', 'units', 'ci/lint', 'docs/**', 'docs/*', '/docs/**/', 'ci/lint/**', 'ci/unit/x*', 'src/*n.yml', 'ci/unit/action.yml/x') { @{ Pattern = $pattern } }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ p1 = $Pattern } { param($p1) Test-SfAttributePatternApart -Pattern $p1 -Folder 'ci/unit' } | Should -BeTrue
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
        $codes.Count | Should -Be 13
        InModuleScope SoftwareFactory -Parameters @{ codes = $codes } {
            param($codes)
            $entry = { param($why) [ordered]@{ why = $why; file = 'a.yml'; job = 'j'; step = $null; called = 'b' } }
            $texts = @($codes | ForEach-Object { Get-SfCalledFileProblemText -Entry (& $entry $_) })
            @($texts | Where-Object { $_ } | Sort-Object -Unique).Count | Should -Be 13
            # The last sentence tells the owner what to do.
            foreach ($text in $texts) { $text | Should -Match '(?:^|\. )(?:Write|Correct|Remove|Add|Keep|Make sure|Call) [^.]*(?:\.yml|\.png|\./|[^.])*\.$'; $text | Should -Not -Match 'did not finish\.' }
            foreach ($bad in 'other', 'Cycle', "cycle$([char]0x200B)", '', $null, 1) { Get-SfCalledFileProblemText -Entry (& $entry $bad) | Should -BeNullOrEmpty }
            # Each code that the code writes is a code of the schema.
            $written = foreach ($name in 'Read-SfCalledFile', 'Find-SfCalledFilePath', 'Get-SfTargetCalledText', 'Read-SfMergeProofCalledText', 'Read-SfMergeProofActionFile', 'Read-SfMergeProofFolder', 'Get-SfActionAttributeProblem') {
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
                if ($Why) { $entry['why'] = $Why; $entry['called'] = if ($Why -cin 'attributes', 'attributesNotRead', 'link', 'notThere', 'twoFiles', 'notRead', 'limit') { $script:longCalled } else { $null } }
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
        $script:whys.Count | Should -Be 13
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
                if ($why -cin 'attributes', 'attributesNotRead', 'link') { $words | Should -Match 'tools/x+\.\.\.x+/called' }
                if ($why -cin 'notThere', 'twoFiles', 'notRead', 'limit') { $words | Should -Match 'uses tools/x+\.\.\.x+/called,' }
            }
        }
    }

    It 'the longest problem fits in the limit of the list together with the count of the others' {
        # 370 is the limit in Get-SfCalledFileFinding, and its comment gives the longest problem.
        $entries = @(foreach ($why in $script:whys) { New-SfTestLongEntry -Why $why })
        $longest = InModuleScope SoftwareFactory -Parameters @{ entries = $entries } { param($entries) @($entries | ForEach-Object { (Get-SfCalledFileProblemText -Entry $_ -Short).Length } | Sort-Object)[-1] }
        $longest + ' Other problems: 99999.'.Length | Should -BeLessOrEqual 370
        (InModuleScope SoftwareFactory { (Get-Command Get-SfCalledFileFinding).Definition }).Contains("the longest problem $longest,") | Should -BeTrue -Because "the longest has $longest"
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
            InModuleScope SoftwareFactory -Parameters @{ all = $all } { param($all) Get-SfCiPlan -Target @{ repository = 'contoso/factory-sandbox'; defaultBranch = 'main'; paths = @($all.Keys); files = $all; links = @() } }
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
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/ci.yml', '.github/workflows/other.yml', 'a/action.yml', 'b/action.yaml', 'c/action.yml') -Links @() -Files $files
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
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/one.yml', '.github/workflows/two.yml', 'a/action.yml') -Links @() -Files $files
            $files
        }
        $script:asked | Should -Be @('a/action.yml')
        $files.Contains('a/action.yml') | Should -BeTrue
    }

    It 'the text of a name in another case is not the text of the file' {
        InModuleScope SoftwareFactory { (Get-SfTargetCalledText -Kind action -Path 'a' -Source ([pscustomobject]@{ Index = $null; Paths = @('a/action.yml'); Links = @(); Files = @{ 'A/action.yml' = 'x' } })).State } | Should -BeExactly 'notRead'
    }

    It 'the read of a target whose CI calls no file of its own takes no read' {
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { throw 'no read is allowed' }
        $files = InModuleScope SoftwareFactory -Parameters @{ ci = (New-SfTestCi '      - uses: actions/checkout@v4') } {
            param($ci)
            $files = @{ '.github/workflows/ci.yml' = $ci }
            Read-SfBootstrapCalledFile -Repository 'contoso/x' -Commit 'abc' -Paths @('.github/workflows/ci.yml', 'a/action.yml') -Links @() -Files $files
            $files
        }
        $files.Count | Should -Be 1
    }

    It 'Read-SfBootstrapTarget gives each symbolic link and each submodule, and the called files get them' {
        $script:texts = @{ '.github/workflows/ci.yml' = (New-SfTestCi '      - uses: $/a') }
        $script:asked = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Read-SfBootstrapFileText { $script:asked.Add($Path); $script:texts[$Path] }
        $target = InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees/*') {
                    return @{ truncated = $false; tree = @(
                            @{ path = '.github/workflows/ci.yml'; mode = '100644'; type = 'blob'; sha = '1' * 40 }
                            @{ path = '.gitattributes'; mode = '120000'; type = 'blob'; sha = '5' * 40 }
                            @{ path = 'a/action.yml'; mode = '100644'; type = 'blob'; sha = '6' * 40 }
                            @{ path = 'a/unit'; mode = '120000'; type = 'blob'; sha = '2' * 40 }
                            @{ path = 'lib'; mode = '160000'; type = 'commit'; sha = '3' * 40 }
                            @{ path = 'run'; mode = '100755'; type = 'blob'; sha = '4' * 40 }) }
                }
                if ($Path -like '*/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                @()
            }
            Read-SfBootstrapTarget -Repository 'contoso/app'
        }
        $target.links | Should -Be @('.gitattributes', 'a/unit', 'lib')
        $script:asked | Should -Be @('.github/workflows/ci.yml') -Because 'the text of a link is the text of another path'
        $plan = InModuleScope SoftwareFactory -Parameters @{ target = $target } { param($target) Get-SfCiPlan -Target $target }
        $plan.Sentence.Contains('uses an action, and .gitattributes is a symbolic link or a submodule. Keep the file or the folder itself at that path.') | Should -BeTrue -Because $plan.Sentence
    }

    It 'Read-SfBootstrapTarget asks for the called files' {
        InModuleScope SoftwareFactory { (Get-Command Read-SfBootstrapTarget).ScriptBlock.Ast.Find({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Read-SfBootstrapCalledFile' }, $true) } | Should -Not -BeNullOrEmpty
    }
}

Describe 'the called files: the agent guide and the code say the same thing' {
    BeforeAll {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/agent-guide.md')).Replace("`r`n", "`n")
        $part = [regex]::Match($guide, '(?s)\n### The files that the CI calls\n\n(?<lead>.*?)\n\n(?<rules>(?:(?:  )?- [^\n]+\n)+)\n')
        # A point with points below it is one rule.
        $script:rules = @($part.Groups['rules'].Value.TrimEnd("`n").Replace("`n  - ", ' ') -split "`n" | ForEach-Object { $_.Substring(2) })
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
            attributes     = 'Do not let a `.gitattributes` file change an action'
            attributesNotRead = 'Keep each `.gitattributes` file in UTF-8, with no control character, and at 50,000 characters or less together.'
            link           = 'Use no symbolic link and no submodule'
        }
    }

    It 'has one line for each code, and no line for nothing' {
        $schema = ConvertFrom-Json -InputObject $script:proofSchema -AsHashtable
        $codes = @($schema.properties.ciCalledFiles.oneOf[0].properties.notKnown.items.properties.why.enum)
        (@($script:lines.Keys) | Sort-Object) -join ' ' | Should -BeExactly (($codes | Sort-Object) -join ' ')
        foreach ($code in $script:lines.Keys) { @($script:rules | Where-Object { $_.StartsWith($script:lines[$code], [System.StringComparison]::Ordinal) }).Count | Should -Be 1 -Because $code }
        foreach ($rule in $script:rules) { @($script:lines.Values | Where-Object { $rule.StartsWith($_, [System.StringComparison]::Ordinal) }).Count | Should -BeGreaterThan 0 -Because $rule }
    }

    It 'names each safe attribute of the code, and no other' {
        $rule = @($script:rules | Where-Object { $_.StartsWith($script:lines.attributes, [System.StringComparison]::Ordinal) })[0]
        $said = [regex]::Match($rule, 'These attributes are safe everywhere: (?<safe>[^.]+)\. With `-` or `!` before them, these are safe too: (?<off>[^.]+)\.')
        $said.Success | Should -BeTrue
        $names = { param($text) (@([regex]::Matches($text, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value }) | Sort-Object) -join ' ' }
        $code = InModuleScope SoftwareFactory { Get-SfSafeAttributeName }
        & $names $said.Groups['safe'].Value | Should -BeExactly (((@($code.Always) + 'linguist-*') | Sort-Object) -join ' ')
        & $names $said.Groups['off'].Value | Should -BeExactly (($code.OnlyOff | Sort-Object) -join ' ')
    }

    It 'has the limits of the code' {
        $limits = InModuleScope SoftwareFactory { Get-SfCalledFileLimit }
        "$($limits.Files) $($limits.Levels) $($limits.Characters) $($limits.Nodes) $($limits.Seconds) $($limits.Folders) $($limits.AttributeCharacters)" | Should -BeExactly '20 10 200000 100000 30 50 50000'
        $design = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md')) -replace '\s+', ' '
        $design.Contains('20 files, 10 levels, 200000 characters, 100000 nodes and 30 seconds. Past a limit the answer is Not known') | Should -BeTrue
        $design.Contains('The actions can be in 50 folders at most, with the root and each folder on a path. All `.gitattributes` files on these paths together can have 50000 characters.') | Should -BeTrue
        $design.Contains("The most for one proof is $(1 + $limits.Files + 2 * $limits.Folders): $($limits.Files) files, 1 commit, $($limits.Folders) folders and $($limits.Folders) ``.gitattributes`` files.") | Should -BeTrue
    }

    It 'each form of the guide is one that the code follows: <Uses>' -ForEach @(
        @{ Uses = '$/a'; Form = '`$/<path>`' }, @{ Uses = 'contoso/x@v1'; Form = '`<owner>/<name>@<ref>`' }
        @{ Uses = 'contoso/x/a@v1'; Form = '`<owner>/<name>/<path>@<ref>`' }, @{ Uses = 'docker://alpine'; Form = '`docker://<image>`' }
    ) {
        $script:rules[0].Contains($Form) | Should -BeTrue
        Get-SfTestWalk (New-SfTestCi "      - uses: $Uses") @{ 'a/action.yml' = (New-SfTestAction) } | Should -BeNullOrEmpty
    }
}
