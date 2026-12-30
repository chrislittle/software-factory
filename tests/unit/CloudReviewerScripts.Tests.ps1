#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CLOUD-REVIEWERS-1: the start, status and stop scripts of the two Claude
# cloud reviewers. Each script runs here for real, in a child PowerShell,
# through the runner of the boundary, on the input that the factory writes and
# with the reader that the factory uses.
BeforeDiscovery {
    $script:roles = @(
        @{ WorkType = 'claude-cloud-reviewer'; Kind = 'reviewer'; Who = 'reviewer'; Other = 'security-reviewer'; OtherType = 'claude-cloud-security-reviewer' }
        @{ WorkType = 'claude-cloud-security-reviewer'; Kind = 'security-reviewer'; Who = 'security reviewer'; Other = 'reviewer'; OtherType = 'claude-cloud-reviewer' }
    )
}
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    function New-SfTestInputJson {
        param([string]$Script, [string]$Kind, [string]$WorkType)
        InModuleScope SoftwareFactory -Parameters @{ s = $Script; k = $Kind; w = $WorkType } {
            param($s, $k, $w)
            $rules = if ($k -eq 'builder') { @{} } else { @{ RulesCommit = 'b' * 40 } }
            $body = New-SfWorkerStartRecord -Issue 7 -Item 'SB-EXAMPLE-1' -Kind $k -Round 1 -StartCommit ('a' * 40) -WorkType $w -StartScript 'x' @rules
            New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job 7 -StartRecord (ConvertFrom-SfWorkerStartRecord -Body $body)
        }
    }
    function Invoke-SfTestTemplate {
        param([string]$WorkType, [string]$Name, [string]$InputJson)
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "src/SoftwareFactory/Templates/bootstrap/work-types/$WorkType/$Name.ps1"))
        InModuleScope SoftwareFactory -Parameters @{ t = $text; i = $InputJson } {
            param($t, $i)
            $answer = Invoke-SfWorkerScript -ScriptText $t -InputJson $i -TimeoutSeconds 60
            [pscustomobject]@{ ExitCode = $answer.ExitCode; Json = $answer.Json; Read = (ConvertFrom-SfWorkerScriptResult -Json $answer.Json -ExitCode $answer.ExitCode -InputJson $i) }
        }
    }
}
AfterAll { Unblock-SfExternalCalls }

Describe 'the scripts of <WorkType>' -ForEach $script:roles {
    It 'the start script answers started for its own work type and kind, also a second time' {
        $in = New-SfTestInputJson -Script start -Kind $Kind -WorkType $WorkType
        foreach ($run in 1..2) {
            $answer = Invoke-SfTestTemplate -WorkType $WorkType -Name start -InputJson $in
            $answer.ExitCode | Should -Be 0
            $answer.Read.Result | Should -BeExactly 'ok'
            $answer.Read.Document['result'] | Should -BeExactly 'started' -Because "run $run"
        }
    }

    It 'the start script refuses the other work type, another kind, and a start with no commit' {
        $cases = @(
            @{ In = (New-SfTestInputJson -Script start -Kind $Other -WorkType $OtherType); Words = "This script starts only the work type $WorkType." }
            @{ In = (New-SfTestInputJson -Script start -Kind $Other -WorkType $WorkType); Words = "This script starts only a $Who." }
            @{ In = (New-SfTestInputJson -Script start -Kind builder -WorkType $WorkType); Words = "This script starts only a $Who." }
        )
        foreach ($case in $cases) {
            $answer = Invoke-SfTestTemplate -WorkType $WorkType -Name start -InputJson $case.In
            $answer.ExitCode | Should -Be 0
            $answer.Read.Result | Should -BeExactly 'ok'
            $answer.Read.Document['result'] | Should -BeExactly 'refused'
            $answer.Read.Document['reason'] | Should -BeExactly $case.Words
        }
        foreach ($commit in $null, '', 'abc1234') {
            $doc = New-SfTestInputJson -Script start -Kind $Kind -WorkType $WorkType | ConvertFrom-Json -AsHashtable
            $doc.startCommit = $commit
            $answer = Invoke-SfTestTemplate -WorkType $WorkType -Name start -InputJson ($doc | ConvertTo-Json -Depth 5)
            $result = $answer.Json | ConvertFrom-Json
            $result.result | Should -BeExactly 'refused' -Because "start commit '$commit'"
            $result.reason | Should -BeExactly 'The start record names no start commit, so there is nothing to review.'
        }
    }

    It 'the <_> script refuses an input that it does not know with exit code 2, and writes no result' -ForEach 'start', 'status', 'stop' {
        $name = $_
        foreach ($field in @{ schemaVersion = 2 }, @{ script = $(if ($name -eq 'stop') { 'start' } else { 'stop' }) }) {
            $doc = New-SfTestInputJson -Script $name -Kind $Kind -WorkType $WorkType | ConvertFrom-Json -AsHashtable
            foreach ($key in $field.Keys) { $doc[$key] = $field[$key] }
            $answer = Invoke-SfTestTemplate -WorkType $WorkType -Name $name -InputJson ($doc | ConvertTo-Json -Depth 5)
            $answer.ExitCode | Should -Be 2
            $answer.Json | Should -BeNullOrEmpty
        }
    }

    It 'the status script answers not-known, and the stop script says that it stopped nothing' {
        $in = New-SfTestInputJson -Script status -Kind $Kind -WorkType $WorkType
        $status = Invoke-SfTestTemplate -WorkType $WorkType -Name status -InputJson $in
        $status.Read.Result | Should -BeExactly 'ok'
        $status.Read.Document['result'] | Should -BeExactly 'not-known'
        $in = New-SfTestInputJson -Script stop -Kind $Kind -WorkType $WorkType
        $stop = Invoke-SfTestTemplate -WorkType $WorkType -Name stop -InputJson $in
        $stop.Read.Result | Should -BeExactly 'ok'
        $stop.Read.Document['result'] | Should -BeExactly 'failed'
    }

    It 'the label that starts it is the one of the trigger, and the coordinator writes it as for the Claude cloud builder' {
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; w = $WorkType } {
            param($k, $w)
            $entry = @((Get-SfBootstrapCatalog).workTypes | Where-Object { $_.key -ceq $w })[0]
            $entry.runsOn | Should -BeExactly 'anthropic-cloud'
            # The entry stays to prove until the sandbox run (SF-FIRST-RUN-SANDBOX-1).
            $entry.proof | Should -BeExactly 'to-prove'
            $entry.Contains('measuredBy') | Should -BeFalse
            Get-SfWorkerStartLabel -Entry $entry -Kind $k | Should -BeExactly "start:$k"
        }
    }

    It 'no script calls a program, reads the network or takes a keyboard' {
        foreach ($name in 'start', 'status', 'stop') {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "src/SoftwareFactory/Templates/bootstrap/work-types/$WorkType/$name.ps1"), [ref]$null, [ref]$null)
            $commands = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Sort-Object -Unique)
            $commands | Should -Be @('ConvertFrom-Json', 'ConvertTo-Json')
            [regex]::Matches($ast.Extent.Text, '\[System\.([A-Za-z.]+)\]::') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique | Should -Be 'IO.File'
        }
    }
}
