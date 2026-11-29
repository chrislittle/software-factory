#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-STEP-TABLE-1: the one status comment on a job ticket (design section 4,
# CLAUDE.md hard rules 1 and 13). The document has the schema job-status; it
# sits in the comment body as one fenced json block between two markers. The
# writer refuses a document its schema refuses. The reader gives back the
# document, "none" for no comment, or "not-known" with a reason - never a
# guess at a field.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json'))
    $script:mergedText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.merged.json'))

    function Get-SfSample {
        param([string]$Text = $script:sampleText)
        $Text | ConvertFrom-Json -AsHashtable
    }
    function Write-SfStatus { param($Status) InModuleScope SoftwareFactory -Parameters @{ s = $Status } { param($s) ConvertTo-SfStatusComment -Status $s } }
    function Read-SfStatus { param($Body) InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfStatusComment -Body $b } }

    $script:start = '<!-- software-factory:job-status -->'
    $script:end = '<!-- /software-factory:job-status -->'
    function New-SfBody {
        param([string]$Json)
        "Some words.`n$script:start`n" + '```json' + "`n$Json`n" + '```' + "`n$script:end`n"
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'job status comment: the writer' {

    It 'writes one fenced json block between the two markers' {
        $body = Write-SfStatus (Get-SfSample)
        ([regex]::Matches($body, [regex]::Escape($script:start))).Count | Should -Be 1
        ([regex]::Matches($body, [regex]::Escape($script:end))).Count | Should -Be 1
        $body | Should -Match '(?s)<!-- software-factory:job-status -->\n```json\n\{.*\}\n```\n<!-- /software-factory:job-status -->'
    }

    It 'writes the same text for the same document (a status that did not change is not written again)' {
        (Write-SfStatus (Get-SfSample)) | Should -BeExactly (Write-SfStatus (Get-SfSample))
    }

    It 'writes plain lines for the owner above the block: state, round, reason' {
        $body = Write-SfStatus (Get-SfSample)
        $human = $body.Substring(0, $body.IndexOf($script:start))
        $human | Should -Match 'State: Review\. Round 2 of 3\.'
        $human | Should -Match 'The security reviewer runs on the head commit\.'
        $human | Should -Not -Match 'Waits for the owner'
    }

    It 'says "Waits for the owner." when the owner is needed' {
        $doc = Get-SfSample
        $doc.needsOwner = $true
        $body = Write-SfStatus $doc
        $body.Substring(0, $body.IndexOf($script:start)) | Should -Match 'Waits for the owner\.'
    }

    It 'refuses a document the schema refuses (<What>)' -ForEach @(
        @{ What = 'unknown state';        Change = { param($d) $d.state = 'flying' } }
        @{ What = 'round 4';              Change = { param($d) $d.round = 4 } }
        @{ What = 'merged with no merge'; Change = { param($d) $d.state = 'merged' } }
        @{ What = 'a missing field';      Change = { param($d) $d.Remove('ciResult') } }
        @{ What = 'schema version 2';     Change = { param($d) $d.schemaVersion = 2 } }
    ) {
        $doc = Get-SfSample
        & $Change $doc
        { Write-SfStatus $doc } | Should -Throw '*job-status schema*'
    }

    It 'refuses a reason that holds a marker, so the body never holds two blocks' {
        $doc = Get-SfSample
        $doc.reason = "A reason $script:end with a marker."
        { Write-SfStatus $doc } | Should -Throw '*marker*'
    }

    # The name holds no angle brackets: Pester reads <x> in a name as a template.
    It 'writes no raw angle bracket inside the block, so a value cannot close a marker' {
        $doc = Get-SfSample
        $doc.reason = 'A > B and C < D.'
        $body = Write-SfStatus $doc
        $block = $body.Substring($body.IndexOf('```json'))
        $block = $block.Substring(0, $block.IndexOf($script:end))
        $block | Should -Not -Match '[<>]'
        (Read-SfStatus $body).Status.reason | Should -BeExactly 'A > B and C < D.'
    }
}

Describe 'job status comment: the reader' {

    It 'reads back what the writer wrote, field for field (<Name>)' -ForEach @(
        @{ Name = 'review sample' ; Which = 'sample' }
        @{ Name = 'merged sample' ; Which = 'merged' }
    ) {
        $text = if ($Which -eq 'merged') { $script:mergedText } else { $script:sampleText }
        $doc = Get-SfSample $text
        $r = Read-SfStatus (Write-SfStatus $doc)
        $r.Result | Should -Be 'ok'
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($doc | ConvertTo-Json -Depth 10 -Compress)
    }

    It 'reads a body with Windows line ends' {
        $body = (Write-SfStatus (Get-SfSample)) -replace "`n", "`r`n"
        (Read-SfStatus $body).Result | Should -Be 'ok'
    }

    It 'gives "none" for no comment' {
        $r = Read-SfStatus $null
        $r.Result | Should -Be 'none'
        $r.Status | Should -BeNullOrEmpty
    }

    It 'gives not-known, never a document, for <What>' -ForEach @(
        @{ What = 'no markers';             Body = 'State: Review.';                                          Want = '*no status block*' }
        @{ What = 'two start markers';      Body = 'TWO';                                                     Want = '*no status block*' }
        @{ What = 'end before start';       Body = 'REVERSED';                                                Want = '*no status block*' }
        @{ What = 'no json fence';          Body = 'NOFENCE';                                                 Want = '*no status block*' }
        @{ What = 'broken JSON';            Body = 'JSON:{"schemaVersion": 1,';                               Want = '*not valid JSON*' }
        @{ What = 'a JSON array';           Body = 'JSON:[1,2]';                                              Want = '*not one JSON object*' }
        @{ What = 'no schemaVersion';       Body = 'JSON:{"state":"ready"}';                                  Want = '*schema version*' }
        @{ What = 'schemaVersion 2';        Body = 'V2';                                                      Want = '*schema version 2*' }
        @{ What = 'schemaVersion "1"';      Body = 'VSTRING';                                                 Want = '*schema version*' }
        @{ What = 'a field the schema refuses'; Body = 'BADSTATE';                                            Want = '*does not match the job-status schema*' }
        @{ What = 'an empty body';          Body = '';                                                        Want = '*no status block*' }
    ) {
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $body = switch -Wildcard ($Body) {
            'TWO' { (New-SfBody $script:sampleText) + "`n$script:start`n" }
            'REVERSED' { "$script:end`n" + '```json' + "`n$script:sampleText`n" + '```' + "`n$script:start" }
            'NOFENCE' { "$script:start`n$script:sampleText`n$script:end" }
            'JSON:*' { New-SfBody $Body.Substring(5) }
            'V2' { $good.schemaVersion = 2; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'VSTRING' { $good.schemaVersion = '1'; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'BADSTATE' { $good.state = 'flying'; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            default { $Body }
        }
        $r = Read-SfStatus $body
        $r.Result | Should -Be 'not-known'
        $r.Status | Should -BeNullOrEmpty
        $r.Reason | Should -BeLike $Want
        $r.Reason | Should -BeLike 'Not known:*'
    }

    It 'the not-known reason for an unknown version names the version this factory reads' {
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $good.schemaVersion = 7
        (Read-SfStatus (New-SfBody ($good | ConvertTo-Json -Depth 10))).Reason | Should -BeLike '*schema version 7*reads version 1*'
    }
}

Describe 'job status comment: the contract' {

    It 'the writer and the reader use the schema file in schemas/' {
        # The reader refuses what the schema refuses: a field the schema does
        # not have (additionalProperties false) is refused by the reader too.
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $good['extra'] = 1
        (Read-SfStatus (New-SfBody ($good | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
        { Write-SfStatus $good } | Should -Throw '*job-status schema*'
    }

    It 'the schema refuses a merge record on a job that is not merged' {
        $good = $script:mergedText | ConvertFrom-Json -AsHashtable
        $good.state = 'ci'
        { Write-SfStatus $good } | Should -Throw '*job-status schema*'
    }
}
