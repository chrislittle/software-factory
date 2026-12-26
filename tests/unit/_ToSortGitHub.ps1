# A job at To sort in the model of GitHub of Coordinator.Tests.ps1: the values
# and the helpers that more than one of its Describe blocks needs. Moved here
# from Coordinator.Tests.ps1 by SF-COORDINATOR-TEST-SPLIT-1, which divided one
# large block into several, so that no part of the file alone limits a CI run.
#
# Dot-source it in a Describe's BeforeAll: the BeforeAll of the file has the
# model (New-SfFakeGitHub) and the sample texts that it uses. A helper that
# only one Describe needs stays there. Not named *.Tests.ps1: Pester discovers
# only test files.

. (Join-Path $PSScriptRoot '_DeciderGitHub.ps1')

# ---- the job at To sort, and the decider's answer on its job ticket
$script:sortItem = 'docs/backlog/sf-demo-1-a-demo-item.md'
$script:sortAnswer = '{"schemaVersion":3,"issue":7,"item":"SF-DEMO-1","intake":{"answer":"eligible","reason":"r"},"scope":{"answer":"one-job","reason":"r"},"complexity":{"answer":"simple","reason":"r"},"risk":{"answer":"normal","reason":"r"},"doneMeans":{"answer":"written","sentences":["The page shows the count of open job tickets.","A test proves the count."],"reason":"r"}}'
# Changed on purpose by SF-INTAKE-READY-1: an eligible answer moves the
# job on. So the end state of a job with such an answer is Building
# with one builder start, not a wait at To sort.
$script:sortEnd = 'complexity:simple,factory:building,round:1,scope:one-job,start:copilot-cloud-agent,worker:copilot-coding-agent'
# The decider source of the settings sample: a GitHub App that no
# other role uses.
$script:deciderLogin = 'contoso-decider[bot]'
$script:deciderApp = 'contoso-decider'
function New-SfSortAnswerBody {
    param([string]$Json = $script:sortAnswer)
    InModuleScope SoftwareFactory -Parameters @{ j = $Json } { param($j) New-SfJobFactsAnswerComment -Answer ($j | ConvertFrom-Json -AsHashtable) }
}
function New-SfSortGitHub {
    <#
        The model with job 7 at To sort, no job fact label, and its
        item file on main. -Answer: the decider's answer comment is on
        the job ticket, from the decider source.
    #>
    param([string]$Paths = 'docs/demo.md', [switch]$Answer)
    $g = New-SfFakeGitHub
    $i = $g.issues['7']
    $i.labels.Clear()
    $i.labels.Add('factory:to-sort')
    $i.body = "The item file is $script:sortItem."
    $g.files[$script:sortItem] = "# SF-DEMO-1: a demo item`n`n**OPEN.** Filed 2026-12-14. Kind: code.`n`n> **Paths** | $Paths |`n> **Needs** | none |`n"
    if ($Answer) { $null = Add-SfFakeComment -Gh $g -Issue 7 -Body (New-SfSortAnswerBody) -Login $script:deciderLogin -App $script:deciderApp }
    $g
}

# ---- the intake answer (SF-INTAKE-READY-1)
$script:atReady = 'complexity:simple,factory:ready,scope:one-job,worker:copilot-coding-agent'
$script:hostArgs = @{ comment = @{}; none = @{ Lock = 'none' } }
function Get-SfAnswerWith {
    <# The good answer with other values. #>
    param([hashtable]$Change = @{})
    $d = $script:sortAnswer | ConvertFrom-Json -AsHashtable
    foreach ($k in $Change.Keys) { if ($d[$k] -is [System.Collections.IDictionary]) { $d[$k].answer = $Change[$k] } else { $d[$k] = $Change[$k] } }
    $d | ConvertTo-Json -Depth 5 -Compress
}
function New-SfIntakeGitHub {
    <# The model at To sort with the decider workflow on, the factory paused, and one answer of the decider (-Json, or $null for none). #>
    param([AllowNull()][object]$Json = $script:sortAnswer, [ValidateSet('comment', 'none')][string]$Lock = 'comment', [string[]]$Labels = @(), [switch]$NotPaused)
    $g = New-SfSortGitHub
    Set-SfFakeDecider -Gh $g -RegistryText $script:registryText -ActionsHost:($Lock -eq 'none')
    if (-not $NotPaused) { Add-SfFakeLabelEvent -Gh $g }
    foreach ($l in $Labels) { $g.issues['7'].labels.Add($l) }
    if ($null -ne $Json) { $null = Add-SfFakeComment -Gh $g -Issue 7 -Body (New-SfSortAnswerBody $Json) -Login $script:deciderLogin -App $script:deciderApp }
    $g
}
function Invoke-SfIntakeRun {
    param($Gh, [double]$Minutes = 1, [string]$Lock = 'comment')
    $Gh.clock = $Gh.clock.AddMinutes($Minutes)
    $more = $script:hostArgs[$Lock]
    Invoke-SfCoordinatorRun -Repository $script:repo -Issue '7' @more
}
function Get-SfStateLabels { param($Gh) @($Gh.issues['7'].labels | Where-Object { $_ -clike 'factory:*' -and $_ -cne 'factory:needs-owner' }) }
function Set-SfOwnerWait {
    <# The event of the needs-owner label that the coordinator wrote, or its removal by -Login. #>
    param($Gh, [ValidateSet('labeled', 'unlabeled')][string]$Kind, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = $null)
    Add-SfFakeLabelEvent -Gh $Gh -Issue 7 -Name 'factory:needs-owner' -Kind $Kind -Login $Login -App $App
}
function Set-SfFakeTitle {
    <# A new title of job 7, with its issue event in the shape of GitHub's page "Issue event types" (renamed). #>
    param($Gh, [string]$Title, [string]$Login = 'contoso-owner')
    $i = $Gh.issues['7']
    Sync-SfFakeLabelEvent -Gh $Gh -Issue 7
    $Gh.nextId++
    $i.events.Add([ordered]@{
            id = $Gh.nextId; event = 'renamed'; rename = [ordered]@{ from = $i.title; to = $Title }
            actor = [ordered]@{ login = $Login }; performed_via_github_app = $null
            created_at = $Gh.clock.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
        })
    $i.title = $Title
}
function New-SfRiskWaitGitHub {
    <# A job that waits at To sort with the doubt about the risk, after one run. #>
    param([string]$Lock = 'comment', [switch]$NotPaused)
    $g = New-SfIntakeGitHub -Json (Get-SfAnswerWith @{ risk = 'not-sure' }) -Lock $Lock -NotPaused:$NotPaused
    Use-SfFakeGitHub $g
    $null = Invoke-SfIntakeRun $g -Lock $Lock
    (Get-SfStatusDoc $g).reason | Should -BeLike 'Risk: Not known. The decider is not sure.*'
    $g.issues['7'].labels | Should -Contain 'factory:needs-owner'
    $g
}
function Assert-SfRiskNotAccepted {
    <# The job waits with the doubt, and the reason names the newest title change. #>
    param($Gh)
    Get-SfStateLabels $Gh | Should -Be @('factory:to-sort')
    $Gh.issues['7'].labels | Should -Contain 'factory:needs-owner'
    @(Get-SfStarts $Gh).Count | Should -Be 0
    $at = @($Gh.issues['7'].events | Where-Object { $_.event -ceq 'renamed' })[-1].created_at
    (Get-SfStatusDoc $Gh).needsOwner | Should -BeTrue
    (Get-SfStatusDoc $Gh).reason | Should -BeLike "Risk: Not known. The decider is not sure.*The title of the job ticket changed at $($at.Replace('T', ' ').Replace('Z', '')) UTC.*"
}

# ---- what "done" means, stored at intake (SF-DONE-MEANS-INTAKE-1)
$script:doneTwo = @('The page shows the count of open job tickets.', 'A test proves the count.')
$script:doneOther = @('Another answer is true.', 'Another test proves it.')
function Get-SfDoneAnswer {
    <# The good answer, with another answer for what "done" means. #>
    param([string]$Answer = 'written', [object[]]$Sentences = $script:doneTwo, [hashtable]$Change = @{})
    $c = $Change.Clone()
    $d = (Get-SfAnswerWith $c) | ConvertFrom-Json -AsHashtable
    $d.doneMeans = @{ answer = $Answer; sentences = @($Sentences); reason = 'r' }
    $d | ConvertTo-Json -Depth 5 -Compress
}
function Get-SfStatusComments { param($Gh) @($Gh.issues['7'].comments | Where-Object { ([string]$_.body).Contains('<!-- software-factory:job-status -->') }) }
function Add-SfDeciderAnswer { param($Gh, [string]$Json) $null = Add-SfFakeComment -Gh $Gh -Issue 7 -Body (New-SfSortAnswerBody $Json) -Login $script:deciderLogin -App $script:deciderApp }
function Remove-SfDeciderAnswer { param($Gh) foreach ($c in @($Gh.issues['7'].comments | Where-Object { $_.user.login -ceq $script:deciderLogin })) { $null = $Gh.issues['7'].comments.Remove($c) } }
function Close-SfOwnerWait { param($Gh) Set-SfOwnerWait $Gh labeled -App 'claude'; $Gh.clock = $Gh.clock.AddMinutes(1); Set-SfOwnerWait $Gh unlabeled }
$script:doneSorted = 'complexity:simple,factory:needs-owner,factory:to-sort,scope:one-job'
function Set-SfSecondItem {
    <# The job ticket is for another item now: its title, its text and the item file. #>
    param($Gh)
    $path = 'docs/backlog/sf-demo-2-another-item.md'
    $Gh.issues['7'].title = 'SF-DEMO-2: another item'
    $Gh.issues['7'].body = "The item file is $path."
    $Gh.files[$path] = ([string]$Gh.files[$script:sortItem]).Replace('SF-DEMO-1', 'SF-DEMO-2')
}
function Assert-SfNoOldSentence {
    <# After the item changed: no status comment gives the old answer the new item, and Ready needs the new sentences. #>
    param($Gh)
    $doc = Get-SfStatusDoc $Gh
    if ($doc.item -ceq 'SF-DEMO-2' -and $doc.doneMeans.answer -cne 'none') { @($doc.doneMeans.sentences) | Should -BeExactly $script:doneOther }
    if ($Gh.issues['7'].labels -ccontains 'factory:ready') {
        $doc.item | Should -BeExactly 'SF-DEMO-2'
        @($doc.doneMeans.sentences) | Should -BeExactly $script:doneOther
    }
}
