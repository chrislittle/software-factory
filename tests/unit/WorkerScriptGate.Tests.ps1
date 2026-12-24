#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKTYPE-SCRIPTS-GATE-1 (design section 5, The scripts check before a
# worker start; section 7, How a worker starts): the coordinator starts no
# worker whose scripts it cannot see.
#
# Pure logic only: which paths the coordinator reads for one registry entry,
# the answer for one kind of worker from what the reads found, and the reason
# the step table gives the owner. A script that GitHub does not have is
# missing; a script the coordinator did not read is Not known, never present
# and never missing (CLAUDE.md hard rule 13). Nothing here calls GitHub.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function New-SfGateRegistry {
        <# The sample registry through its reader, after -Change on the document. #>
        param([scriptblock]$Change)
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) | ConvertFrom-Json -AsHashtable
        if ($Change) { & $Change $doc }
        $json = $doc | ConvertTo-Json -Depth 20
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        if ($read.Result -ne 'ok') { throw "The test registry is refused: $($read.Reason)" }
        $read.Registry
    }
    function Get-SfGateEntry {
        param([System.Collections.IDictionary]$Registry, [string]$Key)
        @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $Key })[0]
    }
    function Get-SfGatePaths {
        param([AllowNull()][object]$Entry)
        InModuleScope SoftwareFactory -Parameters @{ e = $Entry } { param($e) Get-SfWorkerScriptReadPath -Entry $e }
    }
    function Get-SfGateAnswer {
        param([AllowNull()][object]$Entry, [string]$Kind = 'builder', [System.Collections.IDictionary]$Found = @{})
        InModuleScope SoftwareFactory -Parameters @{ e = $Entry; k = $Kind; f = $Found } { param($e, $k, $f) Get-SfWorkerScriptAnswer -Entry $e -Kind $k -Found $f }
    }
    function Get-SfGateWords {
        param([AllowNull()][object]$Answers, [string[]]$Kinds)
        InModuleScope SoftwareFactory -Parameters @{ a = $Answers; k = $Kinds } { param($a, $k) Get-SfWorkerScriptStopWords -Answers $a -Kinds $k }
    }
    function New-SfGateFound {
        <# Every read path of the entry, found, then -Missing set to not found. #>
        param([System.Collections.IDictionary]$Entry, [string[]]$Missing = @())
        $found = [ordered]@{}
        foreach ($path in (Get-SfGatePaths $Entry)) { $found[$path] = ($Missing -cnotcontains $path) }
        $found
    }

    $script:builderKey = 'claude-code-pc-builder'
    $script:builderName = 'Claude Code builder on the PC'
    $script:startPath = ".factory/work-types/$script:builderKey/start.ps1"
    $script:statusPath = ".factory/work-types/$script:builderKey/status.ps1"
    $script:stopPath = ".factory/work-types/$script:builderKey/stop.ps1"
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the paths the coordinator reads for one work type (Get-SfWorkerScriptReadPath)' {
    It 'gives the start, status and stop script of the entry, in that order' {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        Get-SfGatePaths $entry | Should -Be @($script:startPath, $script:statusPath, $script:stopPath)
    }

    It 'leaves out a path that is not a .ps1 file under .factory/: nothing reads it' {
        $registry = New-SfGateRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.stop = 'tools/stop.ps1' } } }
        Get-SfGatePaths (Get-SfGateEntry $registry $script:builderKey) | Should -Be @($script:startPath, $script:statusPath)
    }

    It 'reads one path once when two scripts name it' {
        $registry = New-SfGateRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.stop = $e.scripts.status } } }
        Get-SfGatePaths (Get-SfGateEntry $registry $script:builderKey) | Should -Be @($script:startPath, $script:statusPath)
    }

    It 'gives nothing for no entry' {
        @(Get-SfGatePaths $null).Count | Should -Be 0
    }
}

Describe 'the answer for one kind of worker (Get-SfWorkerScriptAnswer)' {
    It 'is present when GitHub has each of the three scripts' {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry)
        $a.result | Should -BeExactly 'present'
        $a.reason | Should -BeNullOrEmpty
    }

    It 'is missing when GitHub has no <Script> script, and the reason names the kind, the work type, the script and its path' -ForEach @(
        @{ Script = 'start' }
        @{ Script = 'status' }
        @{ Script = 'stop' }
    ) {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        $gone = ".factory/work-types/$script:builderKey/$Script.ps1"
        $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $gone)
        $a.result | Should -BeExactly 'missing'
        $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:builderName has no $Script script ($gone) on the default branch. Add each script that is not there to the default branch."
    }

    It 'names each missing script in one sentence' {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $script:startPath, $script:statusPath, $script:stopPath)
        $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:builderName has no start script ($script:startPath), no status script ($script:statusPath) and no stop script ($script:stopPath) on the default branch. Add each script that is not there to the default branch."
    }

    It 'names the kind of a <Kind>' -ForEach @(
        @{ Kind = 'reviewer'; Key = 'claude-reviewer'; Word = 'reviewer'; Name = 'Claude reviewer' }
        @{ Kind = 'security-reviewer'; Key = 'claude-security-reviewer'; Word = 'security reviewer'; Name = 'Claude security reviewer' }
    ) {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $Key
        $gone = ".factory/work-types/$Key/start.ps1"
        $a = Get-SfGateAnswer -Entry $entry -Kind $Kind -Found (New-SfGateFound $entry -Missing $gone)
        $a.result | Should -BeExactly 'missing'
        $a.reason | Should -BeExactly "The coordinator starts no $Word. The work type $Name has no start script ($gone) on the default branch. Add each script that is not there to the default branch."
    }

    It 'refuses a path that is not a .ps1 file under .factory/, with no read of it' {
        $registry = New-SfGateRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.stop = 'tools/stop.ps1' } } }
        $entry = Get-SfGateEntry $registry $script:builderKey
        $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry)
        $a.result | Should -BeExactly 'missing'
        $a.reason | Should -BeExactly "The coordinator starts no builder. The stop script of the work type $script:builderName (tools/stop.ps1) is not a .ps1 file under .factory/. Write each script path in the registry as a .ps1 file under .factory/."
    }

    It 'says both steps when one script is missing and one path is outside .factory/' {
        $registry = New-SfGateRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.stop = '.factory/../stop.ps1' } } }
        $entry = Get-SfGateEntry $registry $script:builderKey
        $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $script:startPath)
        $a.result | Should -BeExactly 'missing'
        $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:builderName has no start script ($script:startPath) on the default branch. The stop script of the work type $script:builderName (.factory/../stop.ps1) is not a .ps1 file under .factory/. Add each script that is not there to the default branch. Write each script path in the registry as a .ps1 file under .factory/."
    }

    It 'is Not known, never present or missing, when a path was not read' {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        $found = New-SfGateFound $entry
        $found.Remove($script:statusPath)
        $a = Get-SfGateAnswer -Entry $entry -Found $found
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeExactly "Not known: the coordinator could not read the scripts of the work type $script:builderName. The coordinator starts no builder."
    }

    It 'is Not known when a read gave no yes or no' {
        $entry = Get-SfGateEntry (New-SfGateRegistry) $script:builderKey
        $found = New-SfGateFound $entry
        $found[$script:startPath] = 'yes'
        (Get-SfGateAnswer -Entry $entry -Found $found).result | Should -BeExactly 'not-known'
    }

    It 'is Not known for no entry: the registry has no work type for the kind' {
        $a = Get-SfGateAnswer -Entry $null -Kind 'security-reviewer'
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeExactly 'Not known: the registry has no work type for the security reviewer, so the coordinator could not read its scripts. The coordinator starts no security reviewer.'
    }

    Context 'a long name or path (review of SF-WORKTYPE-SCRIPTS-GATE-1: the status reason holds 1000 characters)' {
        BeforeAll {
            $script:longName = 'Contoso builder ' + ('n' * 484)
            $script:cutName = $script:longName.Substring(0, 37) + '...'
            function New-SfLongEntry {
                <# The builder entry with a 500-character name and each script path of -Shape: in (a long .ps1 path under .factory/) or out (a long path outside it). #>
                param([string[]]$Shape = @('in', 'in', 'in'))
                $names = 'start', 'status', 'stop'
                $paths = @{}
                for ($i = 0; $i -lt 3; $i++) {
                    $paths[$names[$i]] = if ($Shape[$i] -ceq 'in') { ".factory/$($names[$i])-" + ('a' * 480) + '.ps1' } else { "tools/$($names[$i])-" + ('b' * 480) + '.ps1' }
                }
                # A closure has its own script scope: take the name in a local.
                $entryName = $script:longName
                $registry = New-SfGateRegistry -Change ({
                        param($d)
                        foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.name = $entryName; foreach ($k in $paths.Keys) { $e.scripts[$k] = $paths[$k] } } }
                    }.GetNewClosure())
                Get-SfGateEntry $registry $script:builderKey
            }
        }

        It 'cuts the name to 40 characters and each path to 80, with ... at the cut' {
            $entry = New-SfLongEntry
            $gone = [string]$entry['scripts']['start']
            $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $gone)
            $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:cutName has no start script ($($gone.Substring(0, 77))...) on the default branch. Add each script that is not there to the default branch."
        }

        It 'cuts the name in a Not known reason too' {
            $entry = New-SfLongEntry
            (Get-SfGateAnswer -Entry $entry -Found @{}).reason | Should -BeExactly "Not known: the coordinator could not read the scripts of the work type $script:cutName. The coordinator starts no builder."
        }

        It 'names each of three missing scripts when the cut reason fits in 495 characters' {
            $entry = New-SfLongEntry
            $paths = @(Get-SfGatePaths $entry)
            $cut = @($paths | ForEach-Object { $_.Substring(0, 77) + '...' })
            $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $paths)
            $a.result | Should -BeExactly 'missing'
            $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:cutName has no start script ($($cut[0])), no status script ($($cut[1])) and no stop script ($($cut[2])) on the default branch. Add each script that is not there to the default branch."
        }

        It 'names only the first script and counts the rest when the whole reason is longer than 495 characters' {
            $entry = New-SfLongEntry -Shape 'out', 'out', 'out'
            $start = [string]$entry['scripts']['start']
            $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry)
            $a.result | Should -BeExactly 'missing'
            $a.reason | Should -BeExactly "The coordinator starts no builder. The start script of the work type $script:cutName ($($start.Substring(0, 77))...) is not a .ps1 file under .factory/. The work type has 2 more script paths that are not a .ps1 file under .factory/. Write each script path in the registry as a .ps1 file under .factory/."
        }

        It 'counts the paths outside .factory/ apart from the missing scripts' {
            $entry = New-SfLongEntry -Shape 'in', 'out', 'out'
            $start = [string]$entry['scripts']['start']
            $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $start)
            $a.reason | Should -BeExactly "The coordinator starts no builder. The work type $script:cutName has no start script ($($start.Substring(0, 77))...) on the default branch. The work type has 2 more script paths that are not a .ps1 file under .factory/. Add each script that is not there to the default branch. Write each script path in the registry as a .ps1 file under .factory/."
        }

        It 'counts the missing scripts after a first path outside .factory/' {
            $entry = New-SfLongEntry -Shape 'out', 'in', 'in'
            $start = [string]$entry['scripts']['start']
            $a = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing @(Get-SfGatePaths $entry))
            $a.reason | Should -BeExactly "The coordinator starts no builder. The start script of the work type $script:cutName ($($start.Substring(0, 77))...) is not a .ps1 file under .factory/. The default branch does not have 2 more scripts of the work type. Add each script that is not there to the default branch. Write each script path in the registry as a .ps1 file under .factory/."
        }

        It 'keeps each mix of missing scripts and paths outside .factory/ within 495 characters, and two kinds within 1000' {
            $checked = 0
            foreach ($a0 in 'in', 'out') {
                foreach ($a1 in 'in', 'out') {
                    foreach ($a2 in 'in', 'out') {
                        $entry = New-SfLongEntry -Shape $a0, $a1, $a2
                        $answer = Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing @(Get-SfGatePaths $entry))
                        $answer.result | Should -BeExactly 'missing'
                        $answer.reason.Length | Should -BeLessOrEqual 495
                        $words = Get-SfGateWords -Answers @{ reviewer = $answer; 'security-reviewer' = $answer } -Kinds 'reviewer', 'security-reviewer'
                        $words.Length | Should -BeLessOrEqual 1000
                        $checked++
                    }
                }
            }
            $checked | Should -Be 8
        }
    }

    It 'reads an entry that is off as it reads one that is on: the start uses it all the same' {
        $registry = New-SfGateRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.on = $false } } }
        $entry = Get-SfGateEntry $registry $script:builderKey
        (Get-SfGateAnswer -Entry $entry -Found (New-SfGateFound $entry -Missing $script:startPath)).result | Should -BeExactly 'missing'
    }
}

Describe 'the reason the step table gives (Get-SfWorkerScriptStopWords)' {
    BeforeAll {
        $script:present = [ordered]@{ result = 'present'; reason = $null }
        $script:missingB = [ordered]@{ result = 'missing'; reason = 'The coordinator starts no builder. B.' }
        $script:missingR = [ordered]@{ result = 'missing'; reason = 'The coordinator starts no reviewer. R.' }
        $script:unknownS = [ordered]@{ result = 'not-known'; reason = 'Not known: S.' }
    }

    It 'is nothing when each kind it starts has its scripts' {
        Get-SfGateWords -Answers @{ reviewer = $script:present; 'security-reviewer' = $script:present } -Kinds 'reviewer', 'security-reviewer' | Should -BeNullOrEmpty
    }

    It 'reads only the kinds it starts' {
        Get-SfGateWords -Answers @{ builder = $script:present; reviewer = $script:missingR } -Kinds 'builder' | Should -BeNullOrEmpty
    }

    It 'gives the reason of a kind whose script is missing' {
        Get-SfGateWords -Answers @{ builder = $script:missingB } -Kinds 'builder' | Should -BeExactly 'The coordinator starts no builder. B.'
    }

    It 'gives the reason of a kind that is Not known' {
        Get-SfGateWords -Answers @{ 'security-reviewer' = $script:unknownS } -Kinds 'security-reviewer' | Should -BeExactly 'Not known: S.'
    }

    It 'gives each reason, in the order of the kinds' {
        Get-SfGateWords -Answers @{ reviewer = $script:missingR; 'security-reviewer' = $script:unknownS } -Kinds 'reviewer', 'security-reviewer' | Should -BeExactly 'The coordinator starts no reviewer. R. Not known: S.'
    }

    It 'is Not known for an answer it cannot read: <Case>' -ForEach @(
        @{ Case = 'no answer for the kind'; Answers = @{} }
        @{ Case = 'no answers'; Answers = $null }
        @{ Case = 'an answer that is not a document'; Answers = @{ builder = 'present' } }
        @{ Case = 'a result it does not know'; Answers = @{ builder = @{ result = 'maybe'; reason = $null } } }
        @{ Case = 'a missing script with no reason'; Answers = @{ builder = @{ result = 'missing'; reason = '' } } }
        @{ Case = 'a Not known with no reason'; Answers = @{ builder = @{ result = 'not-known'; reason = $null } } }
        @{ Case = 'a result in another case'; Answers = @{ builder = @{ result = 'Present'; reason = $null } } }
    ) {
        Get-SfGateWords -Answers $Answers -Kinds 'builder' | Should -BeExactly 'Not known: the coordinator could not read the scripts of the builder. The coordinator starts no builder.'
    }
}
