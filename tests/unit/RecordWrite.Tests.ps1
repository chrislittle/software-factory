#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-RECORD-WRITE-1: the reviewers write the record that the merge proof reads
# (design section 5, Who writes each record).
#
# The reviewer and the security reviewer post their own records. The words
# of each record come from one place each:
# - the verdict words from Get-SfRecordVerdictText, which the guard and the
#   step table read too;
# - the gaming words from Get-SfGamingAnswerText;
# - the record line from New-SfRecordLine, which the start record gives the
#   reviewer after "Record line:".
#
# The contract tests build a record from the TEMPLATE'S OWN WORDS (the agent
# definitions that the bootstrap writes) and from the start record that the
# coordinator writes, then give it to the record reader, the step table's
# verdict reader, the worker reader and the guard. So a template and its
# reader cannot drift apart: a change to either one fails here.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:passingJson = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/merge-proof.json'))
    $script:decisionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/guard-decision.schema.json'))
    # The head commit of the sample proof, and an older commit of the branch.
    $script:head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
    $script:older = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'
    $script:rules = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7'

    function New-SfTestProof { ConvertFrom-Json -InputObject $script:passingJson -AsHashtable }

    function Invoke-SfTestGuard {
        <# Runs the public guard on a proof, and checks the decision against its schema. #>
        param([Parameter(Mandatory)][hashtable]$Proof)
        $out = Test-SfMergeAllowed -ProofJson (ConvertTo-Json -InputObject $Proof -Depth 20)
        $schemaErrors = $null
        Test-Json -Json $out -Schema $script:decisionSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors |
            Should -BeTrue -Because "the decision must match its schema: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
        ConvertFrom-Json -InputObject $out -AsHashtable
    }

    function Get-SfTestTemplate {
        <# The agent definition that the bootstrap writes for one role, as one text. #>
        param([Parameter(Mandatory)][string]$Role)
        InModuleScope SoftwareFactory -Parameters @{ r = $Role } { param($r) Get-SfBootstrapTemplateText -Name "agents/$r.md" }
    }

    function Get-SfTestTemplateWords {
        <#
            The words that a template tells its reviewer to write, read from
            the template itself: the two verdict words, and the two gaming
            answers. A template that does not give them fails here.
        #>
        param([Parameter(Mandatory)][string]$Role)
        $text = (Get-SfTestTemplate -Role $Role) -replace '\s+', ' '
        $verdict = [regex]::Match($text, 'The first line is exactly `Verdict: (?<pass>[^`]+)` or `Verdict: (?<fix>[^`]+)`\.')
        $verdict.Success | Should -BeTrue -Because "the $Role template gives its two verdict words"
        $gaming = [regex]::Match($text, 'It is exactly `(?<solves>Gaming: [^`]+)` or `(?<games>Gaming: [^`]+)`\.')
        $gaming.Success | Should -BeTrue -Because "the $Role template gives its two gaming lines"
        [pscustomobject]@{
            Pass = $verdict.Groups['pass'].Value; Fix = $verdict.Groups['fix'].Value
            Solves = $gaming.Groups['solves'].Value; Games = $gaming.Groups['games'].Value
        }
    }

    function Get-SfTestStartRecordLine {
        <#
            The line after "Record line:" in the start record that the
            coordinator writes for one worker, or $null when it has none.
        #>
        param([Parameter(Mandatory)][string]$Kind, [AllowNull()][string]$StartCommit)
        $body = InModuleScope SoftwareFactory -Parameters @{ k = $Kind; c = $StartCommit; r = $script:rules } {
            param($k, $c, $r)
            $rulesCommit = if ($k -ceq 'builder') { $null } else { $r }
            New-SfWorkerStartRecord -Issue 16 -Item 'SF-EXAMPLE-1' -Kind $k -Round 1 -StartCommit $c -WorkType 'claude-reviewer' `
                -StartScript '.factory/work-types/claude-reviewer/start.ps1' -RulesCommit $rulesCommit
        }
        $found = @(($body -split "`n") | Where-Object { $_ -clike 'Record line:*' })
        if (-not $found.Count) { return $null }
        $found.Count | Should -Be 1 -Because 'a start record has at most one record line'
        $found[0].Substring('Record line: '.Length)
    }

    function New-SfTestComment {
        <# A job ticket comment, as the GitHub REST interface gives it. Made and never edited. #>
        param([Parameter(Mandatory)][long]$Id, [Parameter(Mandatory)][string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][string]$App = 'claude')
        $comment = @{
            id = $Id; body = $Body; user = @{ login = $Login }
            created_at = '2026-12-05T10:00:00Z'; updated_at = '2026-12-05T10:00:00Z'
            html_url = "https://example.com/issues/16#issuecomment-$Id"
            performed_via_github_app = $null
        }
        if ($App) { $comment.performed_via_github_app = @{ slug = $App } }
        $comment
    }

    function New-SfTestReport {
        <#
            A reviewer's report in the template's own shape: the verdict
            line, the line of what "done" means, the gaming line, and the
            findings. No record line: the writer adds it.
        #>
        param([Parameter(Mandatory)][string]$Verdict, [AllowNull()][string]$Gaming, [string[]]$Findings = @())
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("Verdict: $Verdict")
        $lines.Add('What "done" means: checked, 2 sentences')
        if ($Gaming) { $lines.Add($Gaming) }
        foreach ($f in $Findings) { $lines.Add($f) }
        $lines -join "`n"
    }

    function ConvertTo-SfTestRecord {
        <# The record comment body from the writer, which must not refuse it. #>
        param([Parameter(Mandatory)][string]$Kind, [Parameter(Mandatory)][string]$Report, [Parameter(Mandatory)][string]$RecordLine)
        $built = InModuleScope SoftwareFactory -Parameters @{ k = $Kind; t = $Report; l = $RecordLine } {
            param($k, $t, $l) ConvertTo-SfRecordComment -Kind $k -Report $t -RecordLine $l
        }
        $built.Problem | Should -BeNullOrEmpty
        $built.Body
    }

    function Get-SfTestRecord {
        param([object[]]$Comments, [object[]]$Sources, [string]$Kind, [string]$Head = $script:head)
        InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $Sources; k = $Kind; h = $Head } {
            param($c, $s, $k, $h) Get-SfMergeProofRecord -Comments $c -TrustedSources $s -Kind $k -HeadCommit $h
        }
    }

    function Get-SfTestGaming {
        param([object[]]$Comments, [object[]]$Sources)
        InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $Sources; h = $script:head } {
            param($c, $s, $h) Get-SfMergeProofGaming -Comments $c -TrustedSources $s -HeadCommit $h
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the verdict words: one place for each word' {

    It 'gives SHIP, CLEAN and FIX FIRST' {
        $words = InModuleScope SoftwareFactory { Get-SfRecordVerdictText }
        $words.Ship | Should -BeExactly 'SHIP'
        $words.Clean | Should -BeExactly 'CLEAN'
        $words.FixFirst | Should -BeExactly 'FIX FIRST'
    }

    It 'gives each kind its pass word: SHIP for a review, CLEAN for a security pass' {
        InModuleScope SoftwareFactory { Get-SfRecordPassVerdict -Kind reviewer } | Should -BeExactly 'SHIP'
        InModuleScope SoftwareFactory { Get-SfRecordPassVerdict -Kind securityReviewer } | Should -BeExactly 'CLEAN'
    }

    It 'the step table reads the same words: <Kind> <Word> is <Want>' -ForEach @(
        @{ Kind = 'reviewer'; Word = 'SHIP'; Want = 'ship' }
        @{ Kind = 'reviewer'; Word = 'FIX FIRST'; Want = 'fix' }
        @{ Kind = 'reviewer'; Word = 'CLEAN'; Want = 'other' }
        @{ Kind = 'securityReviewer'; Word = 'CLEAN'; Want = 'pass' }
        @{ Kind = 'securityReviewer'; Word = 'FIX FIRST'; Want = 'fix' }
        @{ Kind = 'securityReviewer'; Word = 'SHIP'; Want = 'other' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; w = $Word } { param($k, $w) ConvertTo-SfStepVerdict -Kind $k -Word $w } | Should -BeExactly $Want
    }
}

Describe 'the record line: the start record gives it to each reviewer' {

    It 'gives the <Kind> the record line of kind <RecordKind> for its start commit' -ForEach @(
        @{ Kind = 'reviewer'; RecordKind = 'reviewer' }
        @{ Kind = 'security-reviewer'; RecordKind = 'securityReviewer' }
    ) {
        $line = Get-SfTestStartRecordLine -Kind $Kind -StartCommit $script:head
        $line | Should -BeExactly "<!-- software-factory:record kind=$RecordKind commit=$($script:head) -->"
        $line | Should -BeExactly (InModuleScope SoftwareFactory -Parameters @{ k = $RecordKind; c = $script:head } { param($k, $c) New-SfRecordLine -Kind $k -Commit $c })
    }

    It 'gives no record line to a builder, or to a reviewer with no start commit' {
        Get-SfTestStartRecordLine -Kind builder -StartCommit $script:head | Should -BeNullOrEmpty
        Get-SfTestStartRecordLine -Kind reviewer -StartCommit $null | Should -BeNullOrEmpty
    }

    It 'refuses a record line for a commit that is not a full commit id, or a kind with no record' {
        { InModuleScope SoftwareFactory { New-SfRecordLine -Kind reviewer -Commit 'abc123' } } | Should -Throw
        { InModuleScope SoftwareFactory { New-SfRecordLine -Kind builder -Commit ('a' * 40) } } | Should -Throw
    }

    It 'never reads the start record itself as a record, even when the coordinator and the reviewer share a source' {
        # Today the install gives the coordinator and the reviewer one
        # source (design section 13), so the start record comes from a
        # trusted reviewer source. Its "Record line:" line is not a record line.
        $body = InModuleScope SoftwareFactory -Parameters @{ c = $script:head; r = $script:rules } {
            param($c, $r)
            New-SfWorkerStartRecord -Issue 16 -Item 'SF-EXAMPLE-1' -Kind reviewer -Round 1 -StartCommit $c -WorkType 'claude-reviewer' `
                -StartScript '.factory/work-types/claude-reviewer/start.ps1' -RulesCommit $r
        }
        $sources = (New-SfTestProof).settings.trustedSources
        $record = Get-SfTestRecord -Comments @(New-SfTestComment -Id 5 -Body $body) -Sources $sources -Kind reviewer
        $record.found | Should -BeFalse
    }
}

Describe 'the templates and the factory''s own review skills: one first line' {

    It 'the reviewer template gives SHIP and FIX FIRST, the words of the guard' {
        $words = InModuleScope SoftwareFactory { Get-SfRecordVerdictText }
        $t = Get-SfTestTemplateWords -Role reviewer
        $t.Pass | Should -BeExactly $words.Ship
        $t.Fix | Should -BeExactly $words.FixFirst
    }

    It 'the security reviewer template gives CLEAN and FIX FIRST, the words of the guard, and never SHIP' {
        $words = InModuleScope SoftwareFactory { Get-SfRecordVerdictText }
        $t = Get-SfTestTemplateWords -Role security-reviewer
        $t.Pass | Should -BeExactly $words.Clean
        $t.Fix | Should -BeExactly $words.FixFirst
        (Get-SfTestTemplate -Role security-reviewer) | Should -Not -Match ([regex]::Escape('Verdict: ' + $words.Ship))
        ((Get-SfTestTemplate -Role security-reviewer) -replace '\s+', ' ') | Should -Match ([regex]::Escape('With no finding, the first line is `Verdict: ' + $words.Clean + '`.'))
    }

    It 'the agent description of each role names the same first line' {
        $words = InModuleScope SoftwareFactory { Get-SfRecordVerdictText }
        $files = InModuleScope SoftwareFactory {
            Get-SfAgentFilePlan -Entries @(@{ key = 'claude-reviewer'; on = $true }, @{ key = 'claude-security-reviewer'; on = $true })
        }
        $reviewer = @($files | Where-Object path -CEQ '.claude/agents/factory-reviewer.md')
        $security = @($files | Where-Object path -CEQ '.claude/agents/factory-security-reviewer.md')
        $reviewer.Count | Should -Be 1
        $security.Count | Should -Be 1
        $reviewer[0].text | Should -Match ([regex]::Escape("First line: Verdict: $($words.Ship) or Verdict: $($words.FixFirst)."))
        $security[0].text | Should -Match ([regex]::Escape("First line: Verdict: $($words.Clean) or Verdict: $($words.FixFirst)."))
    }

    It 'the factory''s own <Skill> skill starts its report with Verdict: <Pass> | FIX FIRST' -ForEach @(
        @{ Skill = 'review-rules'; Pass = 'SHIP' }
        @{ Skill = 'security-review'; Pass = 'CLEAN' }
    ) {
        # The factory's own agents (sf-reviewer, sf-security-reviewer) take
        # their report shape from these skills. The first line of the shape
        # is the first line in its fenced block.
        $words = InModuleScope SoftwareFactory { Get-SfRecordVerdictText }
        $want = @{ SHIP = $words.Ship; CLEAN = $words.Clean }[$Pass]
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot ".claude/skills/$Skill/SKILL.md"))
        $m = [regex]::Match($text, '(?m)^```\r?\n(?<first>[^\r\n]+)\r?\n')
        $m.Success | Should -BeTrue -Because "the $Skill skill has a report shape in a fenced block"
        $m.Groups['first'].Value | Should -BeExactly "Verdict: $want | $($words.FixFirst)"
    }

    It 'each factory agent takes its report shape from its skill: <Agent>' -ForEach @(
        @{ Agent = 'sf-reviewer'; Skill = 'review-rules' }
        @{ Agent = 'sf-security-reviewer'; Skill = 'security-review' }
    ) {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot ".claude/agents/$Agent.md")) -replace '\s+', ' '
        $text | Should -Match ([regex]::Escape("Use the report shape of the ``$Skill`` skill"))
    }

    It 'tells each reviewer to end its report with the record line of its start record, once, never edited: <Role>' -ForEach @(
        @{ Role = 'reviewer' }
        @{ Role = 'security-reviewer' }
    ) {
        $text = (Get-SfTestTemplate -Role $Role) -replace '\s+', ' '
        $report = $text.Substring($text.IndexOf('## Report', [StringComparison]::Ordinal))
        foreach ($sentence in @(
                'Post the whole report as one comment on the job ticket. That comment is your record.'
                'The last line is the text after `Record line:` on that line of the start record. Copy it exactly.'
                'Read the start record as raw text: a page can hide that text.'
                'Post it yourself, with the account that your session runs as. The coordinator never posts a record for you.'
                'If the start record has no `Record line:`, or its record line does not name the start commit, stop.'
                'No other line starts with `<!-- software-factory:record`.'
                'Post the comment once. Never edit it, and never post a second record.'
                'Post no end record after it. If your prompt names a command that opens the pull request, run it after the record. The command decides if it opens one. Then your work is done. Never open a pull request in another way.'
            )) {
            $report | Should -Match ([regex]::Escape($sentence)) -Because $sentence
        }
        # The record line goes after the findings: the last line.
        $report.IndexOf('Then one line for each finding', [StringComparison]::Ordinal) | Should -BeLessThan $report.IndexOf('The last line is the text after', [StringComparison]::Ordinal)
        # Review round 1: the coordinator and the reviewers share one account
        # in the default install (until SF-REVIEWER-APP-1), so an order to
        # post with an account other than the session's cannot be obeyed.
        $report | Should -Not -Match 'never with the account of the coordinator'
    }
}

Describe 'the writer of a record comment (ConvertTo-SfRecordComment)' {

    BeforeAll {
        $script:reviewLine = "<!-- software-factory:record kind=reviewer commit=$($script:head) -->"
        $script:securityLine = "<!-- software-factory:record kind=securityReviewer commit=$($script:head) -->"
        function Invoke-SfTestWriter {
            param([string]$Kind, [string]$Report, [string]$RecordLine)
            InModuleScope SoftwareFactory -Parameters @{ k = $Kind; t = $Report; l = $RecordLine } {
                param($k, $t, $l) ConvertTo-SfRecordComment -Kind $k -Report $t -RecordLine $l
            }
        }
    }

    It 'puts the record line last, after the report, and keeps the one gaming line' {
        $report = New-SfTestReport -Verdict 'SHIP' -Gaming 'Gaming: solves the problem' -Findings @('src/a.ps1:3 - a note, Low')
        $built = Invoke-SfTestWriter -Kind reviewer -Report $report -RecordLine $script:reviewLine
        $built.Problem | Should -BeNullOrEmpty
        $lines = @($built.Body -split "`n" | Where-Object { $_ -ne '' })
        $lines[0] | Should -BeExactly 'Verdict: SHIP'
        $lines[-1] | Should -BeExactly $script:reviewLine
        @($lines | Where-Object { $_ -match '^gaming:' }).Count | Should -Be 1
    }

    It 'takes a report with Windows line ends and spaces at the end' {
        $report = "Verdict: CLEAN  `r`nWhat ""done"" means: Not known`r`nGaming: solves the problem`r`n"
        $built = Invoke-SfTestWriter -Kind securityReviewer -Report $report -RecordLine $script:securityLine
        $built.Problem | Should -BeNullOrEmpty
        $built.Body | Should -Not -Match "`r"
        ($built.Body -split "`n")[0] | Should -BeExactly 'Verdict: CLEAN'
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a review with CLEAN'; Kind = 'reviewer'; Verdict = 'CLEAN'; Gaming = 'Gaming: solves the problem' }
        @{ What = 'a security pass with SHIP, the old word of the template'; Kind = 'securityReviewer'; Verdict = 'SHIP'; Gaming = 'Gaming: solves the problem' }
        @{ What = 'a verdict word in another case'; Kind = 'reviewer'; Verdict = 'Ship'; Gaming = 'Gaming: solves the problem' }
        @{ What = 'a verdict outside the set'; Kind = 'reviewer'; Verdict = 'LGTM'; Gaming = 'Gaming: solves the problem' }
        @{ What = 'a review with no gaming line'; Kind = 'reviewer'; Verdict = 'SHIP'; Gaming = $null }
        @{ What = 'a gaming line with other words'; Kind = 'reviewer'; Verdict = 'SHIP'; Gaming = 'Gaming: probably fine' }
        @{ What = 'a gaming answer in another case'; Kind = 'reviewer'; Verdict = 'SHIP'; Gaming = 'Gaming: Solves the problem' }
        @{ What = 'a security pass with a gaming line with other words'; Kind = 'securityReviewer'; Verdict = 'CLEAN'; Gaming = 'Gaming: n/a' }
    ) {
        $built = Invoke-SfTestWriter -Kind $Kind -Report (New-SfTestReport -Verdict $Verdict -Gaming $Gaming) -RecordLine $(if ($Kind -ceq 'reviewer') { $script:reviewLine } else { $script:securityLine })
        $built.Body | Should -BeNullOrEmpty
        $built.Problem | Should -BeLike 'Not known: *'
    }

    It 'refuses a report with two gaming lines, for both kinds: <Kind>' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'securityReviewer' }) {
        $pass = InModuleScope SoftwareFactory -Parameters @{ k = $Kind } { param($k) Get-SfRecordPassVerdict -Kind $k }
        $report = New-SfTestReport -Verdict $pass -Gaming 'Gaming: solves the problem' -Findings @('gaming: games the checks')
        $built = Invoke-SfTestWriter -Kind $Kind -Report $report -RecordLine $(if ($Kind -ceq 'reviewer') { $script:reviewLine } else { $script:securityLine })
        $built.Body | Should -BeNullOrEmpty
        $built.Problem | Should -BeLike 'Not known: *'
    }

    It 'takes a security pass with no gaming line: the guard reads the reviewer''s line only' {
        $built = Invoke-SfTestWriter -Kind securityReviewer -Report (New-SfTestReport -Verdict 'CLEAN' -Gaming $null) -RecordLine $script:securityLine
        $built.Problem | Should -BeNullOrEmpty
    }

    It 'refuses a report that has a record line already' {
        $report = New-SfTestReport -Verdict 'SHIP' -Gaming 'Gaming: solves the problem' -Findings @("  <!-- software-factory:record kind=reviewer commit=$($script:older) -->")
        $built = Invoke-SfTestWriter -Kind reviewer -Report $report -RecordLine $script:reviewLine
        $built.Body | Should -BeNullOrEmpty
        $built.Problem | Should -BeLike 'Not known: *'
    }

    It 'refuses a record line of another kind, a record line that is not one, and an empty report' {
        (Invoke-SfTestWriter -Kind reviewer -Report (New-SfTestReport -Verdict 'SHIP' -Gaming 'Gaming: solves the problem') -RecordLine $script:securityLine).Problem | Should -BeLike 'Not known: *'
        (Invoke-SfTestWriter -Kind reviewer -Report (New-SfTestReport -Verdict 'SHIP' -Gaming 'Gaming: solves the problem') -RecordLine 'Record line: none').Problem | Should -BeLike 'Not known: *'
        (Invoke-SfTestWriter -Kind reviewer -Report (New-SfTestReport -Verdict 'SHIP' -Gaming 'Gaming: solves the problem') -RecordLine "<!-- software-factory:record kind=reviewer commit=$($script:head) base=$($script:older) -->").Problem | Should -BeLike 'Not known: *'
        (Invoke-SfTestWriter -Kind reviewer -Report '' -RecordLine $script:reviewLine).Problem | Should -BeLike 'Not known: *'
    }

    It 'refuses a report whose verdict is not on the first line' {
        $report = "Review of the branch.`nVerdict: SHIP`nGaming: solves the problem"
        (Invoke-SfTestWriter -Kind reviewer -Report $report -RecordLine $script:reviewLine).Problem | Should -BeLike 'Not known: *'
    }
}

Describe 'the contract: a record built from the template''s own words reaches the reader and the guard' {

    BeforeAll {
        $script:proofSettings = (New-SfTestProof).settings
        $script:sources = @($script:proofSettings.trustedSources)

        function New-SfTestTemplateRecord {
            <#
                One record comment, built from the template's own words, the
                start record's own record line and the writer.
            #>
            param([string]$Role, [string]$Kind, [switch]$FixFirst, [switch]$Games, [long]$Id = 30, [string]$Login = 'contoso-owner', [AllowNull()][string]$App = 'claude', [string[]]$Findings = @())
            $t = Get-SfTestTemplateWords -Role $Role
            $verdict = if ($FixFirst) { $t.Fix } else { $t.Pass }
            $gaming = if ($Games) { $t.Games } else { $t.Solves }
            $line = Get-SfTestStartRecordLine -Kind $Role -StartCommit $script:head
            $body = ConvertTo-SfTestRecord -Kind $Kind -Report (New-SfTestReport -Verdict $verdict -Gaming $gaming -Findings $Findings) -RecordLine $line
            New-SfTestComment -Id $Id -Body $body -Login $Login -App $App
        }
    }

    It 'the record reader reads the review as SHIP and the security pass as CLEAN, for the head commit, from the trusted source' {
        $comments = @(
            (New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 30)
            (New-SfTestTemplateRecord -Role security-reviewer -Kind securityReviewer -Id 31)
        )
        $review = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind reviewer
        $review.found | Should -BeTrue
        $review.verdict | Should -BeExactly 'SHIP'
        $review.commit | Should -BeExactly $script:head
        $review.source.kind | Should -BeExactly 'reviewer'
        $review.source.login | Should -BeExactly 'contoso-owner'
        $review.source.performedViaGitHubApp | Should -BeExactly 'claude'
        $security = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind securityReviewer
        $security.found | Should -BeTrue
        $security.verdict | Should -BeExactly 'CLEAN'
        $security.commit | Should -BeExactly $script:head
        $security.source.kind | Should -BeExactly 'securityReviewer'
        $gaming = Get-SfTestGaming -Comments $comments -Sources $script:sources
        $gaming.found | Should -BeTrue
        $gaming.answer | Should -BeExactly 'solves the problem'
        $gaming.commit | Should -BeExactly $script:head
    }

    It 'the guard allows the merge on these records, with the gaming check on and the security pass needed' {
        $comments = @(
            (New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 30)
            (New-SfTestTemplateRecord -Role security-reviewer -Kind securityReviewer -Id 31)
        )
        $proof = New-SfTestProof
        $proof.settings.gamingCheck | Should -BeTrue -Because 'the gaming check is on in the sample'
        $proof.review = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind reviewer
        $proof.securityPass = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind securityReviewer
        $proof.gaming = Get-SfTestGaming -Comments $comments -Sources $script:sources
        $decision = Invoke-SfTestGuard $proof
        @($decision.reasons | ForEach-Object { '{0}:{1}' -f $_.check, $_.outcome }) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -BeExactly 'allow'
        $decision.headCommit | Should -BeExactly $script:head
    }

    It 'a security pass with no finding reaches the guard as CLEAN, on a branch that needs the security pass' {
        # The sample changes a guard path, so the guard needs a security pass.
        $none = New-SfTestProof
        $none.securityPass = @{ found = $false }
        @((Invoke-SfTestGuard $none).reasons | Where-Object check -CEQ 'securityPass').Count | Should -Be 1
        $comments = @(
            (New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 30)
            (New-SfTestTemplateRecord -Role security-reviewer -Kind securityReviewer -Id 31 -Findings @())
        )
        $proof = New-SfTestProof
        $proof.securityPass = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind securityReviewer
        $proof.securityPass.verdict | Should -BeExactly 'CLEAN'
        $decision = Invoke-SfTestGuard $proof
        @($decision.reasons | Where-Object check -CEQ 'securityPass').Count | Should -Be 0
        $decision.decision | Should -BeExactly 'allow'
    }

    It 'the guard refuses the template''s FIX FIRST: <Role>' -ForEach @(
        @{ Role = 'reviewer'; Kind = 'reviewer'; Field = 'review'; Check = 'review' }
        @{ Role = 'security-reviewer'; Kind = 'securityReviewer'; Field = 'securityPass'; Check = 'securityPass' }
    ) {
        $comments = @(New-SfTestTemplateRecord -Role $Role -Kind $Kind -FixFirst -Id 32 -Findings @('src/a.ps1:3 - what happens, High'))
        $proof = New-SfTestProof
        $proof[$Field] = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind $Kind
        $proof[$Field].verdict | Should -BeExactly 'FIX FIRST'
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -BeExactly 'refuse'
        @($decision.reasons | Where-Object { $_.check -ceq $Check -and $_.outcome -ceq 'refused' }).Count | Should -Be 1
    }

    It 'the guard refuses the template''s games-the-checks answer' {
        $comments = @(New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Games -Id 33)
        $proof = New-SfTestProof
        $proof.review = Get-SfTestRecord -Comments $comments -Sources $script:sources -Kind reviewer
        $proof.gaming = Get-SfTestGaming -Comments $comments -Sources $script:sources
        $proof.gaming.answer | Should -BeExactly 'games the checks'
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -BeExactly 'refuse'
        @($decision.reasons | Where-Object check -CEQ 'gaming').Count | Should -Be 1
    }

    It 'the step table reads the records as ship and pass, and the reviewer as finished' {
        $start = InModuleScope SoftwareFactory -Parameters @{ c = $script:head; r = $script:rules } {
            param($c, $r)
            New-SfWorkerStartRecord -Issue 16 -Item 'SF-EXAMPLE-1' -Kind reviewer -Round 1 -StartCommit $c -WorkType 'claude-reviewer' `
                -StartScript '.factory/work-types/claude-reviewer/start.ps1' -RulesCommit $r
        }
        $comments = @(
            (New-SfTestComment -Id 20 -Body $start)
            (New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 30)
            (New-SfTestTemplateRecord -Role security-reviewer -Kind securityReviewer -Id 31)
        )
        $read = InModuleScope SoftwareFactory -Parameters @{ c = $comments; s = $script:sources; h = $script:head } {
            param($c, $s, $h) Get-SfJobVerdicts -Comments $c -TrustedSources $s -HeadCommit $h
        }
        $read.Known | Should -BeTrue
        @($read.Verdicts | Where-Object kind -CEQ 'reviewer')[0].verdict | Should -BeExactly 'ship'
        @($read.Verdicts | Where-Object kind -CEQ 'security-reviewer')[0].verdict | Should -BeExactly 'pass'
        $workers = InModuleScope SoftwareFactory -Parameters @{ c = $comments; s = $script:sources } {
            param($c, $s)
            Get-SfJobWorkers -Comments $c -CoordinatorSources @($s | Where-Object { $_['kind'] -ceq 'coordinator' }) -TrustedSources $s -Owners @('contoso-owner')
        }
        $workers.Known | Should -BeTrue
        @($workers.Workers).Count | Should -Be 1
        $workers.Workers[0].state | Should -BeExactly 'finished'
    }

    It 'when the factory merges by itself, a record from the reviewer''s own GitHub App counts, and one from the coordinator''s account does not' {
        # The decision of design section 5: the reviewer posts with its own
        # identity. A record that the coordinator posted carries the
        # coordinator's login, and the guard refuses it.
        $proof = New-SfTestProof
        $proof.settings.factoryMergesByItself = $true
        $proof.settings.trustedSources = @(
            @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
            @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
            @{ kind = 'securityReviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
            @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null }
            @{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }
        )
        $own = @(
            (New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 30 -Login 'contoso-review[bot]' -App 'contoso-review')
            (New-SfTestTemplateRecord -Role security-reviewer -Kind securityReviewer -Id 31 -Login 'contoso-review[bot]' -App 'contoso-review')
        )
        $proof.review = Get-SfTestRecord -Comments $own -Sources $proof.settings.trustedSources -Kind reviewer
        $proof.securityPass = Get-SfTestRecord -Comments $own -Sources $proof.settings.trustedSources -Kind securityReviewer
        $proof.gaming = Get-SfTestGaming -Comments $own -Sources $proof.settings.trustedSources
        $decision = Invoke-SfTestGuard $proof
        @($decision.reasons | ForEach-Object { '{0}:{1}' -f $_.check, $_.outcome }) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -BeExactly 'allow'

        # The same record, posted by the coordinator's account through a
        # source that also trusts that account for reviews.
        $shared = New-SfTestProof
        $shared.settings.factoryMergesByItself = $true
        $byCoordinator = @(New-SfTestTemplateRecord -Role reviewer -Kind reviewer -Id 34)
        $shared.review = Get-SfTestRecord -Comments $byCoordinator -Sources $shared.settings.trustedSources -Kind reviewer
        $shared.gaming = Get-SfTestGaming -Comments $byCoordinator -Sources $shared.settings.trustedSources
        $shared.review.found | Should -BeTrue
        $refused = Invoke-SfTestGuard $shared
        $refused.decision | Should -BeExactly 'refuse'
        @($refused.reasons | Where-Object { $_.check -ceq 'review' -and $_.outcome -ceq 'refused' }).Count | Should -Be 1
    }
}
