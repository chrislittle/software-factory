@AGENTS.md

# SoftwareFactory - standing brief for agent sessions

**Every agent, whatever its tool, follows this file, [AGENTS.md](AGENTS.md) (imported
above: how work is claimed, branched, written, tested, reviewed and merged) and the
skills in `.claude/skills/`** (the rules and measured facts of one area each).

The Software Factory works the backlog of one target repository with AI workers. Each
backlog item becomes a job ticket (a GitHub issue). A builder builds it to a branch,
reviewers check it, CI runs, and the factory merges it when the guard finds every proof
for the exact commit. The owner watches and acts from one app.

The parts, from the design:
- **Factory coordinator** - moves each job one step by the step table, starts workers,
  merges. A choice in the registry: a GitHub Actions workflow in the target (the host of the first end-to-end run, decided 2026-12-16), Claude Code cloud scheduled tasks (formerly routines), or an Azure Functions app.
- **Guard** - tested code that refuses any job move without its proof.
- **Step table**, **work-type registry**, **version rule**, **per-target settings file**.
- **Decider** - answers the judgement questions from a fixed set of answers, or "not sure".
- **Software Factory app** - the control panel, an HTML artifact. It is only the user
  interface: nothing that moves a job runs in it.

**The design document is authoritative: [`docs/design.md`](docs/design.md).** Read it in
full before your first change. Do not contradict it. An architecture change goes into
`docs/design.md` FIRST, in the same pull request as the code. Every part is proven in the
sandbox repositories (`factory-sandbox`, `factory-sandbox-public`) before it touches a
real repository; nothing points at a real target repository before cut-over, and
cut-over is the owner's decision.

The language is PowerShell 7 with Pester 5 for the guard, the coordinator logic and the
tools, and plain JavaScript (node tests, no build step) for the app.

<!-- copilot-essentials:start -->
## Every task

- The hard rules below bind every change. Load each skill whose area your change touches.
- Run the checks with `./tools/Invoke-SfTests.ps1` (one file: `-TestsOnly -TestPath tests/unit/<File>.Tests.ps1`), never a bare `Invoke-Pester`. Tests never call GitHub, Azure or Claude.
- Read `docs/design.md` before you change a part it describes; change the design first, in the same pull request.
- Before you build a mechanism (a state read, a label write, a lock, a retry), find how the factory already does it and use that.
- Unknown is its own answer. Never report a pass or a fail that nothing measured; the app shows "Not known", never a guess.
- Never state how GitHub, Azure or Claude behave from memory: cite their documentation, the factory's code, or a measurement in the sandbox, or say it is not verified.
- A rule written for one case: check every sibling place it applies - the other branch, the sibling file, the same path one layer along.
- No person's name, email or dated quote in code, tests or tools: write the fact. Decisions and quotes go in docs/backlog or docs/design.md.
- A new agent rule goes in CLAUDE.md (every task), AGENTS.md (how work is done) or a skill (one area), never in a file only one tool reads. Then run `tools/Update-SfCopilotInstructions.ps1`.
<!-- copilot-essentials:end -->

## Hard rules

1. **Contract-first.** Every document that crosses a part boundary has a JSON schema in <!-- copilot-rule: Pass every document that crosses a part boundary (job ticket status, settings file, work-type registry, guard decision) through a JSON schema in /schemas; any schema change bumps schemaVersion and ships with a note in docs/schema-changes.md and a test. -->
   `/schemas` (draft 2020-12) with a valid sample in `schemas/samples/`: the job ticket
   status comment, the per-target settings file, the work-type registry, and the guard's
   decision. Never pass live PowerShell objects across a boundary. Any schema change bumps
   `schemaVersion` and ships with an entry in `docs/schema-changes.md` and a test.

2. **The external call boundary.** Every call the product makes that leaves the process - <!-- copilot-rule: Put every external call (gh, GitHub REST, git push, az, Azure, Claude cloud scheduled task fire or the Claude API, fetch in the app) in src/SoftwareFactory/Private/external/ or src/app/external/; a call anywhere else is a review-blocking defect. -->
   `gh`, the GitHub REST interface, a `git push`, `az`, any Azure call, a Claude cloud scheduled task
   fire or the Claude API - lives in `src/SoftwareFactory/Private/external/`. In the app,
   every `fetch` lives in `src/app/external/`. A call anywhere else in `src/` is a
   review-blocking defect, and `tests/unit/Boundary.Tests.ps1` fails on one. This boundary
   is what makes unit tests mockable.

3. **Idempotent steps.** Every coordinator step is safe to run again: it reads the state <!-- copilot-rule: Make every coordinator step safe to run again - read the state fresh from GitHub, never start a worker that already runs for the job - and give every new step a kill-resume test. -->
   fresh from GitHub each time and never starts a worker that already runs for the job.
   State lives on GitHub and in the repository, never in a session, a memory file or the
   app. A new step needs a kill-resume test: stop it at each point, run it again, and
   prove the job ends in one correct state.

4. **Tests first.** Write the Pester or node tests from the spec before the code. A pull <!-- copilot-rule: Write the Pester or node tests from the spec before the code; a PR without tests for its change fails review. -->
   request without tests for its change fails review. Pure logic goes in functions with
   no external call, so it is unit-testable.

5. **One work item per PR.** Each work item is its own file in `docs/backlog/` with its <!-- copilot-rule: Put one work item in each PR, written as its own file in docs/backlog/ with its Open board line; the board is built by tools/Update-SfBoard.ps1 and never committed. -->
   Open board line (see `docs/backlog/README.md`). The board is shown, never stored:
   `tools/Update-SfBoard.ps1` builds it from the items. A committed board would be a
   file that every pull request edits.

6. **No interactive prompts.** Nothing in the execution path waits for a keyboard (no <!-- copilot-rule: Put no interactive prompt (no Read-Host) in the execution path; a decision is a rule, a factory:needs-owner label, or a stop. -->
   `Read-Host`). A decision is a rule in the step table or the settings file, a job that
   waits with `factory:needs-owner`, or a stop.

7. **Spend discipline.** Azure resources, paid reviews (Copilot code review at Max), the <!-- copilot-rule: Never start an Azure deployment, a paid review or a Claude API run outside the limits the owner set; tests never need Azure, GitHub or Claude. -->
   Claude API credit and cloud scheduled task runs cost money or a limited allowance. Use them only
   within the limits the owner set in the settings file and the registry. Never deploy to
   Azure without the owner's explicit go-ahead in the conversation. Unit tests never need
   Azure, GitHub or Claude.

8. **Naming.** Module `SoftwareFactory`, cmdlet noun prefix `Sf` (`Get-SfJobState`, <!-- copilot-rule: Name the module SoftwareFactory and give cmdlet nouns the prefix Sf. -->
   `Test-SfMoveAllowed`). Tools are `tools/<Verb>-Sf<Noun>.ps1`.

9. **Every word the owner reads is plain ASD-STE100 English with real terms.** One fact <!-- copilot-rule: Write every word the owner reads in ASD-STE100 with real GitHub, Azure, Claude and factory terms only; never use the rejected words belt, inbox, numbers, GitHub cloud or Delivery Desk. -->
   per sentence, active voice, 20 words for an instruction and 25 for a description. Use
   only real terms: the factory's own nouns (job ticket, work type, step table, guard,
   decider, coordinator, Your actions) and GitHub's, Azure's and Claude's own names (pull
   request, label, issue, GitHub App, CI result, Key Vault, cloud scheduled task, Managed Agents).
   Never invent a softer word for a thing that has a name. **Rejected words:** belt,
   inbox, numbers, GitHub cloud, Delivery Desk. The owner-words skill holds the rules.

10. **Anything that opens must offer a way back.** A menu, a panel, a dialog or a form <!-- copilot-rule: Give anything that opens a visible way back and an Escape handler: Close when it only shows information, Cancel when it holds a choice that is not saved. -->
    that opens needs a visible way back AND an Escape handler. The button says **Close**
    when the open part only shows information, and **Cancel** when it holds a choice that
    is not saved. Escape does the same as the button.

11. **NOBODY REAL IS NAMED IN THIS REPOSITORY.** Never write into any tracked file a <!-- copilot-rule: Never write a real person's name or email, a tenant, a subscription id, a Key Vault or App name, a GitHub user handle or a hostname somebody else owns into any tracked file; use example.com, contoso and <placeholder>. -->
    person's name or email, a tenant id or name, a subscription id, a GitHub user handle,
    a Key Vault, GitHub App or installation id, or a hostname somebody else owns. That
    includes test fixtures, sample data, quoted errors and a tool's help. Use
    `example.com`, `contoso` and `<placeholder>`, and say in the write-up that a quote was
    redacted. `tests/unit/NoLiveIdentifiers.Tests.ps1` gates what has a shape (emails,
    ids, GitHub URLs). A name has no shape, so nothing checks it: that is what this rule
    is for.

12. **A merge is decided by rules, never by a model.** The guard decides every merge from <!-- copilot-rule: Decide every merge with the guard's tested rules on proof for the exact commit, never with a model's judgement; each refusal has a test and a mutation check. -->
    proof for the exact commit: `CI result` passed, the review said SHIP on that commit
    (with the security pass where needed), main is merged in, nothing waits for the owner,
    the factory is not paused, and main is green. The merge call carries that commit id.
    No model output, confidence or summary can open the guard. Each refusal has a test and
    a mutation check.

13. **Unknown is its own answer.** A check that could not run, a read that failed, a <!-- copilot-rule: Treat a check that could not run, a failed read or a decider that is not sure as unknown - never as a pass or a fail - and let the job wait for the owner. -->
    decider that is not sure: each is unknown, never a pass and never a fail. A job with an
    unknown proof waits for the owner. The app shows "Not known".

14. **Facts need a source.** Never state how GitHub, Azure or Claude behave from memory. <!-- copilot-rule: Never state how GitHub, Azure or Claude behave from memory; cite their documentation, the factory's code or a sandbox measurement, or say it is not verified. -->
    Cite the documentation page (with the date you read it), the factory's code, or a
    measurement in the sandbox, or say it is not verified. Cloud scheduled tasks are a research
    preview: a fact about them is true only as of the date it was read.

15. **Source hygiene.** No control character in any file this repository writes. Do not <!-- copilot-rule: Write no control character into any file, and never put a backslash escape through Bash; edit with the file tools or PowerShell single-quoted here-strings. -->
    put backslash escapes through Bash: a `\b`, `\v` or `\n` in a shell string becomes a
    control character or a line break inside a regular expression, silently. Use the
    file-edit tool, or PowerShell with a single-quoted here-string. A backtick before a
    letter in a PowerShell double-quoted string is the same trap. `tests/unit/SourceHygiene.Tests.ps1`
    catches control characters; it cannot catch a line break in the wrong place.

## Layout

- `docs/design.md` - the design, authoritative.
- `src/SoftwareFactory/` - the module. `Public/` = exported cmdlets (one file each);
  `Private/external/` = every external call (rule 2); `Private/guard/`, `Private/steps/`
  and the other folders = pure logic.
- `src/app/` - the Software Factory app (an HTML artifact); `src/app/external/` holds its
  GitHub reads and writes.
- `schemas/` - JSON Schema (draft 2020-12); `schemas/samples/` holds valid examples.
- `tests/unit/` - Pester 5, no external calls. `tests/js/` - node tests of the app.
- `tools/` - the test runner, the board, the Copilot instructions generator.
- `docs/backlog/` - the work item ledger, one file per item.
- `.claude/skills/` - the topic rules, one skill per area; `.claude/agents/` - the saved
  agents (`sf-builder`, `sf-reviewer`, `sf-security-reviewer`).
- `.github/workflows/ci.yml` - CI on GitHub-hosted runners; its last job is `CI result`.

Folders that do not exist yet are made by the item that first needs them.

## Generated files - run the tool, or a test fails

| After changing | Run |
|---|---|
| the `Every task` block, a hard rule's title or summary, a skill's name or description, or the review-rules skill | `tools/Update-SfCopilotInstructions.ps1` |
| an Open board line | nothing - the board is built when read (`tools/Update-SfBoard.ps1`) |
| `src/app/demo/demo-snapshot.json`, the example data of the app's demo mode | `tools/Update-SfAppDemo.ps1` |
| a GitHub agentic workflow file (`.github/workflows/*.md`) | `tools/Update-SfAgenticWorkflows.ps1`, then commit the `.md` file, its `.lock.yml` file and `.github/aw/actions-lock.json` |
