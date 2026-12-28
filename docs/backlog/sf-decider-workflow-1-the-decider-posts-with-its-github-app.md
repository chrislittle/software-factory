# SF-DECIDER-WORKFLOW-1: no decider workflow writes the answer with the decider GitHub App's token

**DONE 2026-12-28.** PR: feat/sf-decider-workflow-1-the-decider-answers. Filed 2026-12-14 by SF-DECIDER-SOURCE-1. Kind: code, design and probe.

> **Open board** | Closed since this list was last checked | 1 | **SF-DECIDER-WORKFLOW-1** | 2026-12-28. **A public target gets a workflow that answers the decider's questions with the decider GitHub App's token. The key is never on the runner that runs the model. Nothing starts before the owner accepts it** |

## What is wrong

Design section 5, The decider's identity, makes the decider GitHub App of
the owner the decider's identity. Its key goes in the environment secret
`FACTORY_DECIDER_KEY` of the environment `factory-decider`, which allows the
default branch only. The decider workflow
`.github/workflows/factory-decider.yml` makes an installation token and
posts the answer comment with it (design section 6, What the model reads
and writes).

Nothing writes that workflow yet. The bootstrap does not offer it, and the
work-type registry has no decider work type that starts it. So even after
the owner makes the App (docs/owner-actions.md, action 16), no answer comes
from the App's login, and each new job with a missing job fact waits for
the owner.

## What it must prove

- What starts the workflow is decided and built on the coordinator's side
  (SF-DECIDER-FIRE-1; the note below): the workflow keeps that contract,
  and a test compares its `run-name` and inputs with the coordinator's own.
- Design section 5 first: how the step that makes the token is pinned (a
  full commit SHA).
- A template of the workflow in the factory, and the bootstrap's offer of
  it, with Pester tests: the job references `factory-decider`, its
  `permissions:` are the narrowest that work, every action is pinned by its
  full commit SHA, and no value from an issue or a comment reaches a `run:`
  step through `${{ }}` (the security-review skill, Injection).
- The workflow takes its prompt from the default branch, never from a job
  branch. The model writes only the answer data, and the factory's code
  writes one answer comment (`New-SfDeciderAnswerComment`,
  SF-DECIDER-PROMPT-1).
- The Claude credential (`ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN`)
  is inside the spend limits that the owner set (hard rule 7); the design
  says how. Today nothing enforces `claudeApiUsdPerMonth`, and a
  `CLAUDE_CODE_OAUTH_TOKEN` draws on the owner's Claude plan, not on API
  credit.
- `runs-on` follows design section 5, The decider's identity, Where the
  decider workflow runs: a GitHub-hosted runner on a public target, the
  owner's builder-only pool of single-use self-hosted runners on a private
  target, never a runner of the target's CI. A test holds the template to
  that rule. A sandbox run on the builder-only pool measures that the job
  starts there and gets the environment's secret.
- The workflow wires the prompt and the code of SF-DECIDER-PROMPT-1 (the
  note below). A sandbox run measures that the model, with that prompt,
  writes an answer file that `New-SfDeciderAnswerComment` keeps as it is,
  and that an item that gives the decider an instruction gets `risky`.
- No unit test runs a workflow, makes a token or calls Claude (hard rules 2
  and 7). The sandbox run is SF-DECIDER-SOURCE-1, What it must prove.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

Finding 11 (should fix): the catalogue says things that are not true. `routine-decider` and `claude-api-decider` are on (catalogue lines 354-391), but design lines 1997-2003 say such an answer counts for nothing; the two Claude reviewers say proven (catalogue lines 168, 194) and no run is recorded; a Copilot-only owner is told to make a Claude Code Desktop task (`PcWorkerStart.ps1:498`).

## Note from SF-FIRST-RUN-LIST-1 (2026-12-16)

The first end-to-end run uses the GitHub Actions coordinator (rank 6 of
the list in SF-FIRST-RUN-LIST-1). That coordinator writes its question
record with `GITHUB_TOKEN`, and an event that `GITHUB_TOKEN` makes starts no
new workflow run, except `workflow_dispatch` and `repository_dispatch`
(design section 14.5). So on this host, the `issue_comment` candidate of
design section 5 starts no decider run, and `allowed_bots` does not change
that. Design section 5 must say so when this item chooses the trigger.

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

The catalogue now has the entry `decider-workflow`, with the proof
`not-built`. It is in the starter set, and the bootstrap sets it off until
this item builds it. The role check no longer stops the install for a
missing decider: each job with a missing job fact waits for the owner. When
this item builds the workflow, it sets the proof to `to-prove`, and it
decides in the design whether the role check requires the decider again.

When this item changes the proof, it also changes the role-check reason in
`RegistryRoles.ps1`: today any proof other than `not-built` gives "is off".
A `to-prove` entry that is on in the file but that the owner did not accept
must get a true reason (re-check of SF-WORKTYPE-STARTER-SET-1, note).

## Note from SF-DECIDER-PROMPT-1 (2026-12-16): what this item wires

The prompt and the pure code around the model are built (design section 6,
What the model reads and writes). This item wires them in the workflow, in
this order, for one job ticket:

1. Read the job ticket, its comments and main's settings file through the
   boundary. Call `Get-SfDeciderRun`. If its answer is `skip`, write
   nothing and end the run.
2. Read the item file at `ItemPath` from the default branch. Call
   `New-SfDeciderInput`. If it gives a `Cause`, skip step 3, and call
   `New-SfDeciderAnswerComment -NotSureCause` with that cause in step 4.
3. Write the `Json` to `decider-input.json` (`Get-SfDeciderFileName`) in
   the working folder. Run the Claude Code GitHub Action with the text of
   `Get-SfDeciderPromptText`, from the module copy of the default branch.
   Give the model the tools that read and write a file only: no Bash, no
   `gh`, no tool that writes to GitHub. Find out which token the action
   needs for itself, and give it the narrowest one; the App's token only if
   it must (design section 5, The decider's identity).
4. Call `New-SfDeciderAnswerComment` with the text of
   `decider-answer.json`, or `$null` when the model wrote no file, and the
   `Item` and the issue number of step 1.
5. Call `Get-SfDeciderRun` again with a fresh read of the comments. Post
   the comment with the App's token only if it still says `ask`. Two runs
   for one job at once can each post an answer, and two answers that do
   not agree are Not known: a `concurrency` group for each job ticket
   prevents this.

A test of the workflow template holds each step: the tools of the action,
the prompt from the module copy, and no `${{ }}` text of an issue in a
`run:` step. A sandbox run measures that the model writes the answer file
in the form of the prompt (SF-DECIDER-PROMPT-1 left this to the sandbox).

## Note from SF-DECIDER-FIRE-1 (2026-12-24): the contract that starts it

The coordinator starts the workflow with `workflow_dispatch` on the default
branch (design section 5, The decider's identity, What starts the
workflow). This item must keep each point, with a test of the template:

- The file name is `factory-decider.yml` (`Get-SfDeciderWorkflowFile`).
- The inputs are `job` and `question`, both required and both text. Each
  goes to the script through an environment variable, and the script takes
  only a number.
- `run-name` gives `Factory decider: job <job>, question <question>`. The
  test fills the template's text with two values and compares it with
  `Get-SfDeciderRunName`. With another name, the coordinator does not find
  the run, and it sends a new dispatch in later runs until the 30 minutes
  are past. The coordinator also counts the start from this run when the
  question is gone, so the name and `created_at` bound the Claude use.
- One `concurrency` group for each job ticket, with `cancel-in-progress:
  false`. A second run finds the answer and writes nothing.
- `timeout-minutes` is less than 30 (`Get-SfDeciderAnswerMinutes`).
- The run refuses a commit that is not the head of the default branch, as
  the merge job does: anybody with write access can dispatch it.

The coordinator asks nothing until the registry entry `decider-workflow` is
on with the proof `proven`, or `to-prove` with the owner's flag. So the proof
that this item changes also turns the question on.

A sandbox run measures: the `display_title` of a run with these inputs; how
fast GitHub lists a new run (the coordinator waits 2 minutes,
`Get-SfDeciderStartMinutes`); HTTP 404 for a workflow file that is not
there; a dispatch from the cloud scheduled task host; and that the answer
comment with the App's token starts the coordinator workflow.

## Done (2026-12-28)

What was built, design first (section 5, The two jobs of the decider
workflow; sections 6, 7, 13 and 14.5):

- **The template** `Templates/bootstrap/factory-decider.yml`. The job
  `answer` reads GitHub with a `GITHUB_TOKEN` that only reads, writes one
  data file in an empty folder, runs the model with two file tools, and hands
  over the text of the answer. The job `post` runs no model. It makes the
  App's token, builds the comment from the text with the factory's code, reads
  everything fresh, and posts only when the question still waits. Each job
  first refuses a run that is not on the head of the default branch.
- **The cmdlets** `Test-SfDeciderJobStart`, `Initialize-SfDeciderAnswer`,
  `Read-SfDeciderAnswer` and `Publish-SfDeciderAnswer`. The reads and the one
  comment use the boundary functions that the coordinator has. The merge job
  and the decider jobs share one rule about the head (`Get-SfRunHeadProblem`).
- **The bootstrap's offer** (`Get-SfDeciderWorkflowPlan`): only on a public
  target, with the entry on and the module copy of this factory commit. Else
  Your actions says why.
- **The registry.** The catalogue entry is `to-prove`. A new install has it
  on and not accepted, so nothing starts a model before the owner accepts it.
  The role check gives one of three true reasons: not built, set on and not
  accepted, or off. The role check still does not require a decider.
- **The spend.** With only an API key and `claudeApiUsdPerMonth` 0, no model
  starts. Nothing counts the use above that (SF-DECIDER-SPEND-1).
  The Settings screen of the app says this beside the limit.

Tests: `DeciderWorkflow.Tests.ps1` (new: the template, its scripts run in a
separate PowerShell, the cmdlets with GitHub mocked, the offer),
`ActionsBootstrap.Tests.ps1`, `StarterSet.Tests.ps1` and
`CiContinueOnError.Tests.ps1` (the decider's model step is the one step of a
template that may fail). `app-honest.test.js` (the row of the Claude API
limit).

Mutation checks: 66 applied, 66 caught. The first pass had four that were not
caught. Three showed a missing test, and the tests are now there: the answer
limit in the post job (two mutations) and a registry that cannot be read. One
mutation gave a parse error, and was written again.

Found on the way:

- With both Claude credentials set, Claude Code uses the API key
  (Authentication, read 2026-12-28). So the workflow gives the action the API
  key only when there is no plan token.
- A permission rule `Write(path)` does not match in Claude Code. The rule for
  the answer file is `Edit(path)` (Permissions, read 2026-12-28).

Not done here, and where it is:

- No run is measured: SF-DECIDER-SANDBOX-1 and SF-DECIDER-SOURCE-1 have the
  steps. That the runner of the job `answer` does not get the App's key is not
  verified.
- New items: SF-MERGE-WORKFLOW-ACTIONS-LINE-1, SF-DECIDER-SPEND-1,
  SF-DECIDER-PRIVATE-POOL-1, SF-DECIDER-MAIN-MOVED-1 and SF-DECIDER-NO-FILE-TOOLS-1.
  SF-MERGE-WORKFLOW-COPY-1 now has the decider workflow too.
- The owner's branch scan is needed before the merge: the branch handles the
  key of a GitHub App (AGENTS.md section 5).

### Review of commit e68b93da (SHIP, four notes)

1. **A failed model step got a wrong reason.** The word `run` says only that
   the model was to run, and the second job read it as "it ran". Fixed: the
   step after the model gets the `outcome` of the model step in an environment
   variable, and hands over `ran`, `failed` or `not-known`. A failed step has
   its own cause. Each other outcome, and no word at all, is Not known. An
   answer file that a failed step left is not read. Design section 5 says what
   the words mean. docs/owner-actions.md, action 16, has a new part 4 with the
   repair. The repair was checked with the whole coordinator run
   (`Coordinator.Tests.ps1`). The check found two facts that the design did
   not say. The owner deletes the answer comment first and removes the label
   second. A new question comes only when the old one is 30 minutes old.
   Design section 4 says them now.
2. **Your actions said that the target "gets" a workflow that it has.** Fixed:
   with the file there and the work type not accepted, the sentence says what
   the target has and what is left to do. With the work type accepted, there
   is no sentence, because the bootstrap cannot see a secret and knows of
   nothing that is left. The merge workflow has the same fault:
   SF-MERGE-WORKFLOW-ACTIONS-LINE-1.
3. **An App id with a missing or wrong key.** The model runs, and then the
   token step fails. The job `answer` does not name the key, so it cannot
   check it. Action 16, part 4, says what the owner sees and where to look.
   SF-DECIDER-SANDBOX-1, step 10, measures it.
4. **A run answered whichever question waited.** Fixed, design first (section
   6, A run answers only its own question): the input `question` must be a
   question that counts and is less than 30 minutes old, in both jobs. The
   trace of the concurrency group, a replaced run, and a stop and a second
   start is in the design. A test holds that the question that the coordinator
   starts is one that its run answers. A text that changes while the model
   works on the same question still counts, as the design says for a change
   after the answer (SF-DONE-MEANS-ITEM-CHANGE-1).

Mutation checks of this round: 24 new, and 10 of the first round again:
34 applied, 34 caught.

### Review of commit 830fa84c (SHIP, one note)

The four notes are fixed. The new note: the repair of action 16, part 4, did
not name the cause "The settings file allows no Claude API spend". The check of
the fix (ca249625) found six more sentences that the owner can see and that
action 16 did not name. Fixed: part 4 now has each fixed sentence of a not-sure
answer word for word, with what to do. A test takes the sentences from
`Get-SfDeciderNotSureCause`, `New-SfDeciderInput` and
`New-SfDeciderAnswerComment` and finds each one in action 16. Three mutations,
one for each function, all caught.

The security pass on 830fa84c was CLEAN, with no finding to fix. Its one
note, that no run has measured the file limits of the model, is in
SF-DECIDER-NO-FILE-TOOLS-1 and SF-DECIDER-SANDBOX-1.
