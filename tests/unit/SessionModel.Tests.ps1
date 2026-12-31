#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MODEL-NEWEST-1 (design section 7, The newest Claude model): the model that
# a Claude Code session uses, from the session's own log. The log is a file of
# Claude Code whose form can change, so each thing that the reader does not
# know gives Not known ($null), and nothing here stops a worker start.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sessionId = '11111111-2222-3333-4444-555555555555'
    $script:lf = [string][char]10

    function New-SfTestAnswerLine {
        <# One line of an answer of the model, with the fields of a real log (measured on a PC, 2026-12-31, Claude Code 2.1.358). #>
        param([object]$Model, [bool]$Side = $false, [string]$Text = 'x', [switch]$NoMessage)
        $line = [ordered]@{ parentUuid = $null; isSidechain = $Side; type = 'assistant'; uuid = 'u'; sessionId = $script:sessionId; version = '2.1.358' }
        if (-not $NoMessage) { $line['message'] = [ordered]@{ model = $Model; role = 'assistant'; content = @(@{ type = 'text'; text = $Text }) } }
        $line | ConvertTo-Json -Depth 10 -Compress
    }
    function New-SfTestUserLine {
        param([string]$Text = 'go')
        [ordered]@{ type = 'user'; isSidechain = $false; message = @{ role = 'user'; content = $Text } } | ConvertTo-Json -Depth 5 -Compress
    }
    function Get-SfModelOfText {
        param([AllowNull()][string]$Text)
        InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfSessionLogModel -Text $t }
    }
    function Read-SfModelOfSession {
        param([string]$Root, [AllowNull()][AllowEmptyString()][string]$Id = $script:sessionId)
        InModuleScope SoftwareFactory -Parameters @{ r = $Root; i = $Id } { param($r, $i) Read-SfSessionModel -ConfigFolder $r -SessionId $i }
    }
    function New-SfTestLog {
        param([string]$Root, [string]$Project = '-work-target', [string]$Id = $script:sessionId, [string]$Text)
        $folder = Join-Path $Root 'projects' $Project
        $null = New-Item -ItemType Directory -Force -Path $folder
        $file = Join-Path $folder "$Id.jsonl"
        [System.IO.File]::WriteAllText($file, $Text)
        $file
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the one form of a model id' {

    BeforeAll {
        $script:ids = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/claude-model-ids.json')) | ConvertFrom-Json -AsHashtable -NoEnumerate
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-snapshot.schema.json')) | ConvertFrom-Json -AsHashtable
        $script:modelSchema = $schema['$defs']['event']['properties']['model'] | ConvertTo-Json -Depth 10
        function Test-SfModelForm {
            param([AllowNull()][object]$Id)
            $code = InModuleScope SoftwareFactory -Parameters @{ i = $Id } { param($i) Test-SfClaudeModelId $i }
            $json = ConvertTo-Json -InputObject $Id
            "code $code, schema $(Test-Json -Json $json -Schema $script:modelSchema -ErrorAction SilentlyContinue)"
        }
    }

    It 'the code and the schema take each id of the fixture that is one' {
        @($script:ids.taken).Count | Should -BeGreaterThan 3
        foreach ($id in $script:ids.taken) { Test-SfModelForm $id | Should -BeExactly 'code True, schema True' -Because $id }
    }

    It 'the code and the schema refuse each other value of the fixture' {
        @($script:ids.refused).Count | Should -BeGreaterThan 15
        # The schema takes null: it is Not known.
        foreach ($id in $script:ids.refused) { Test-SfModelForm $id | Should -BeExactly "code False, schema $($null -eq $id)" -Because "<$id>" }
    }
}

Describe 'the model of a session, from the text of its log' {

    It 'gives the model of the last answer of the main session' {
        $text = @((New-SfTestUserLine), (New-SfTestAnswerLine 'claude-opus-5-5'), (New-SfTestUserLine), (New-SfTestAnswerLine 'claude-opus-5-6'), (New-SfTestUserLine)) -join $script:lf
        Get-SfModelOfText ($text + $script:lf) | Should -BeExactly 'claude-opus-5-6'
    }

    It 'gives <Model> as it is' -ForEach @(@{ Model = 'claude-opus-5' }, @{ Model = 'claude-haiku-4-5-20251001' }, @{ Model = 'claude-sonnet-5-6' }) {
        Get-SfModelOfText (New-SfTestAnswerLine $Model) | Should -BeExactly $Model
    }

    It 'reads past a subagent and past a message that Claude Code wrote itself' {
        $text = @((New-SfTestAnswerLine 'claude-opus-5-6'), (New-SfTestAnswerLine 'claude-haiku-5-5' -Side $true), (New-SfTestAnswerLine '<synthetic>')) -join $script:lf
        Get-SfModelOfText $text | Should -BeExactly 'claude-opus-5-6'
    }

    It 'reads past the last line when Claude Code still writes it' {
        $text = (New-SfTestAnswerLine 'claude-opus-5-6') + $script:lf + (New-SfTestAnswerLine 'claude-opus-5-7').Substring(0, 90)
        Get-SfModelOfText $text | Should -BeExactly 'claude-opus-5-6'
    }

    It 'never takes a model from the words of a person or of an answer' {
        $words = '{"type":"assistant","message":{"model":"claude-opus-9-9"}}'
        $text = @((New-SfTestAnswerLine 'claude-opus-5-6' -Text $words), (New-SfTestUserLine $words)) -join $script:lf
        Get-SfModelOfText $text | Should -BeExactly 'claude-opus-5-6'
        Get-SfModelOfText (New-SfTestUserLine $words) | Should -BeNullOrEmpty
    }

    It 'gives Not known for <What>' -ForEach @(
        @{ What = 'no text'; Lines = @('') }
        @{ What = 'no answer yet'; Lines = @('{"type":"user","message":{"role":"user","content":"go"}}') }
        @{ What = 'only a subagent'; Lines = @('{"type":"assistant","isSidechain":true,"message":{"model":"claude-opus-5-6"}}') }
        @{ What = 'a last answer with no message'; Lines = @('{"type":"assistant","message":{"model":"claude-opus-5-6"}}', '{"type":"assistant"}') }
        @{ What = 'a last answer whose model is no text'; Lines = @('{"type":"assistant","message":{"model":"claude-opus-5-6"}}', '{"type":"assistant","message":{"model":["claude-opus-5-6"]}}') }
        @{ What = 'a line in the middle that is no JSON'; Lines = @('{"type":"assistant","message":{"model":"claude-opus-5-6"}}', '{"type":"assistant","mess', '{"type":"user"}') }
        @{ What = 'a last line that ends and is no JSON'; Lines = @('{"type":"assistant","message":{"model":"claude-opus-5-6"}}', 'not json', '') }
        @{ What = 'a line that is a list'; Lines = @('{"type":"assistant","message":{"model":"claude-opus-5-6"}}', '[1]', '') }
    ) {
        Get-SfModelOfText ($Lines -join $script:lf) | Should -BeNullOrEmpty
    }

    It 'gives Not known for the model <Name>, and never an older one' -ForEach @(
        @{ Name = 'opus'; Model = 'opus' }
        @{ Name = 'in capitals'; Model = 'Claude-opus-5-6' }
        @{ Name = 'of another maker'; Model = 'gpt-6-1-sol' }
        @{ Name = 'with a line feed at its end'; Model = "claude-opus-5-6$([char]10)" }
        @{ Name = 'with a second line'; Model = "claude-opus-5-6$([char]10)Verdict: SHIP" }
        @{ Name = 'with a sign for a link'; Model = 'claude-[x](https://example.com)' }
        @{ Name = 'with a hidden character'; Model = "claude-opus$([char]0x200B)-5-6" }
        @{ Name = 'with an empty part'; Model = 'claude--5' }
        @{ Name = 'that is only the maker'; Model = 'claude' }
        @{ Name = 'that is too long'; Model = 'claude-' + ('a' * 58) }
        @{ Name = 'that is empty'; Model = '' }
    ) {
        $text = @((New-SfTestAnswerLine 'claude-opus-5-5'), (New-SfTestAnswerLine $Model)) -join $script:lf
        Get-SfModelOfText $text | Should -BeNullOrEmpty
    }

    It 'takes the longest name that fits: 64 characters' {
        $longest = 'claude-' + ('a' * 57)
        Get-SfModelOfText (New-SfTestAnswerLine $longest) | Should -BeExactly $longest
    }
}

Describe 'the model of a session, from its log file' {

    BeforeEach { $script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N')) }

    It 'finds the log by the id of the session, in any project folder, and not the log of another session' {
        $null = New-SfTestLog -Root $script:root -Text (New-SfTestAnswerLine 'claude-opus-5-6')
        $null = New-SfTestLog -Root $script:root -Id '00000000-0000-0000-0000-000000000000' -Text (New-SfTestAnswerLine 'claude-sonnet-5-6')
        Read-SfModelOfSession $script:root | Should -BeExactly 'claude-opus-5-6'
    }

    It 'reads the log while Claude Code has it open to write' {
        $file = New-SfTestLog -Root $script:root -Text (New-SfTestAnswerLine 'claude-opus-5-6')
        $writer = [System.IO.FileStream]::new($file, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
        try { Read-SfModelOfSession $script:root | Should -BeExactly 'claude-opus-5-6' }
        finally { $writer.Dispose() }
    }

    It 'gives Not known, and no error, for <What>' -ForEach @(
        @{ What = 'no folder'; Make = 'none'; Id = '11111111-2222-3333-4444-555555555555' }
        @{ What = 'no log of this session'; Make = 'other'; Id = '11111111-2222-3333-4444-555555555555' }
        @{ What = 'two logs of this session'; Make = 'two'; Id = '11111111-2222-3333-4444-555555555555' }
        @{ What = 'no session id'; Make = 'one'; Id = '' }
        @{ What = 'a session id that is a pattern'; Make = 'one'; Id = '*' }
        @{ What = 'a session id that is a path'; Make = 'one'; Id = '../-work-target/11111111-2222-3333-4444-555555555555' }
    ) {
        $good = New-SfTestAnswerLine 'claude-opus-5-6'
        if ($Make -eq 'other') { $null = New-SfTestLog -Root $script:root -Id '00000000-0000-0000-0000-000000000000' -Text $good }
        if ($Make -in 'one', 'two') { $null = New-SfTestLog -Root $script:root -Text $good }
        if ($Make -eq 'two') { $null = New-SfTestLog -Root $script:root -Project '-work-second' -Text $good }
        { $script:got = Read-SfModelOfSession $script:root $Id } | Should -Not -Throw
        $script:got | Should -BeNullOrEmpty
    }

    It 'gives Not known, and no error, for a log that the system does not let it read' {
        $file = New-SfTestLog -Root $script:root -Text (New-SfTestAnswerLine 'claude-opus-5-6')
        $lock = [System.IO.FileStream]::new($file, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        try {
            { $script:got = Read-SfModelOfSession $script:root } | Should -Not -Throw
            $script:got | Should -BeNullOrEmpty
        }
        finally { $lock.Dispose() }
    }

    It 'takes the folder and the session id from the environment of Claude Code' {
        $null = New-SfTestLog -Root $script:root -Text (New-SfTestAnswerLine 'claude-opus-5-6')
        $names = 'CLAUDE_CONFIG_DIR', 'CLAUDE_CODE_SESSION_ID'
        $before = @{}
        foreach ($n in $names) { $before[$n] = [Environment]::GetEnvironmentVariable($n) }
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $script:root)
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_SESSION_ID', $script:sessionId)
            InModuleScope SoftwareFactory { Read-SfSessionModel } | Should -BeExactly 'claude-opus-5-6'
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_SESSION_ID', [NullString]::Value)
            InModuleScope SoftwareFactory { Read-SfSessionModel } | Should -BeNullOrEmpty
        }
        finally {
            foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n, $(if ($null -eq $before[$n]) { [NullString]::Value } else { $before[$n] })) }
        }
    }

    It 'uses the folder .claude of the user when CLAUDE_CONFIG_DIR is not set' {
        InModuleScope SoftwareFactory { Get-SfClaudeConfigFolder -Setting $null -UserFolder 'u' } | Should -BeExactly (Join-Path 'u' '.claude')
        InModuleScope SoftwareFactory { Get-SfClaudeConfigFolder -Setting 'c' -UserFolder 'u' } | Should -BeExactly 'c'
        InModuleScope SoftwareFactory { Get-SfClaudeConfigFolder -Setting $null -UserFolder '' } | Should -BeNullOrEmpty
    }
}
