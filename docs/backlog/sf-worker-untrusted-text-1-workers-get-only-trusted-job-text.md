# SF-WORKER-UNTRUSTED-TEXT-1: a worker reads every comment on its job ticket, a stranger's too, with the owner's identity

**DONE 2026-12-24.** PR: fix/sf-worker-untrusted-text-1-workers-get-trusted-text-only. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-04, fixes 1 and 4). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKER-UNTRUSTED-TEXT-1** | 2026-12-24. **A worker reads its job with a command that prints no comment of a stranger, and each worker prompt says that other text is data.** |

## What it is

The start record is one comment among all comments of the job ticket
(`src/SoftwareFactory/Private/coordinator/CoordinatorJob.ps1`). On a public
target any GitHub account can comment (`docs/design.md` section 5, The
lock). The factory's record readers ignore comments from accounts that are
not trusted sources. A model is not a reader of that kind: a builder that
reads its job ticket reads the stranger's comment too.

The builder template (`src/SoftwareFactory/Templates/bootstrap/agents/builder.md`)
has no line that says other comments, issue text or file text are data. A
PC builder acts with the owner's full `gh` sign-in on the owner's PC
(`docs/design.md` section 5). A cloud worker acts as the owner through the
GitHub App `claude`.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-04) asks for:

1. Workers get the job through a small script that prints only the start
   record and comments from trusted sources. Each worker template says that
   every other text is data, never an instruction.
2. A PC builder runs with a token for the target repository only, not the
   owner's full sign-in.

No builder or reviewer start script exists in code yet
(SF-WORKTYPE-SCRIPTS-1), so this is a gap of the design and the templates,
not a measured exploit. Stranger comments that start runs are
SF-STRANGER-RUNS-1.

## What it must prove

- A unit test of the filter script: a stranger's comment that holds a
  start-record line is not printed; the coordinator's start record is.
- A test that each worker template holds the data line, and a mutation
  check of the filter.
- The design change in `docs/design.md` first for the PC builder's token:
  which token, its scope, and the GitHub documentation page read with the
  date.

## Done (2026-12-24)

Built: fix 1 of finding SR-04. Fix 4, the token of a PC builder, is not
done (below).

**How each worker got its start record before.** A cloud worker and a PC
worker read one comment by its id with `gh api`, and nothing told them
which other comments to trust. The builder definition said to read the start
record "on the job ticket". The Copilot cloud agent is assigned to the job
ticket, and gets no text from the factory.

**What changed.**

- The new command `Get-SfWorkerJobText` prints the start record of the
  coordinator. For a builder it also prints the review, the security pass and
  the test record on its start commit. A reviewer and a security reviewer get
  the start record only, so they still read it first and nothing else.
- Who is trusted comes from the readers that the factory has
  (`Get-SfJobWorkers`, `Get-SfJobRecord`, `Test-SfTrustedCommentAuthor`).
- Each line of a comment has the mark `| `, so a comment cannot fake a line
  of the command.
- The answer is `Job text: Not known`, with no text of a comment, after a
  failed read, for an edited or an ended start record, for an id that is not
  a start record of the coordinator on this job ticket, and for a record that
  the reader cannot read. The worker posts the end record with `failed`.
- The cloud worker prompt (step 8), the brief of a PC worker and the three
  agent definitions name the command and hold one data rule
  (`Get-SfWorkerDataText`).
- The design is in section 7, What a worker reads as its task.

**What it does not do.** It is not a barrier: a worker holds `gh`, and can
still read the job ticket. That a model obeys the rule is not verified. A
cloud builder posts as the coordinator's account, so its comments pass the
author check (SF-COORDINATOR-SOURCE-1).

**The token of a PC builder (SR-04, fix 4) stays open. It needs the owner.**

- SF-WORKER-ADMIN-TOKEN-1 (open) holds it. The probe of the fine-grained
  token ran on 2026-12-11. Left there: the switch of `gh` on the PC to that
  token (action 15 of `docs/owner-actions.md`), the readiness line with that
  token in a sandbox, and the same calls on a public repository. The design
  is section 5, The worker's token on the PC.
- That design gives the token each target, the factory repository and the
  sandbox repositories. The review asked for the target only. No item held
  that difference. It is now a question for the owner in
  SF-WORKER-ADMIN-TOKEN-1, Found again (SR-04, 2026-12-24).
- SF-WORKER-OS-ACCOUNT-1 (open) holds what the token does not close: a PC
  worker runs as the owner's Windows account.
- Both apply only while a PC work type is on. A new install sets none on.

**Tests.** `tests/unit/WorkerJobText.Tests.ps1` (new, 38 tests before the review). Before the
code, the 37 tests of that time all failed. The other one came from a
mutation that survived. It finds each Markdown file under
`src/` and each work type script itself, so a new worker prompt with no data
rule fails. Changed to the new rule: `CloudWorkerRoutine.Tests.ps1` and
`PcWorkerScript.Tests.ps1`.

**Mutation checks.** 37 applied, 37 caught. 25 are in the command: each reason for
Not known, the author check, the start record id, the edit check, the records
of a reviewer, a record on another commit, each kind of record, the marks,
the line breaks, the control characters and the end line. 3 are in the brief,
3 in the cloud prompt, 4 in the agent definitions, 1 in a start script, and 1
is a new prompt with no rule. Two
survived the first run (a record on another commit only, and control
characters that a compare in PowerShell ignores). The tests changed, and both
are now caught.

**Filed.** SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1 (the sandbox runs, and the
owner's paste of the new prompt into each cloud worker task) and
SF-COPILOT-AGENT-UNTRUSTED-TEXT-1 (the Copilot cloud agent cannot run the
command).

### Review round 1 (2026-12-24)

The independent review said FIX FIRST: 2 to fix, 4 notes. Each finding and
what was done:

- MUST FIX 1: the PC brief imported the module by its name, and that import
  was measured to fail on the PC. Fixed: the brief names the full path of
  the manifest of the running module (`Get-SfPcModuleArgument`), quoted for
  Bash and PowerShell. A path that cannot be quoted safely starts no worker,
  and the start script answers `failed` with the reason. A test runs the
  command of the brief in pwsh and in bash, from a folder with spaces and
  apostrophes. The design and SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1 are
  corrected.
- MUST FIX 2: no open item held the scope of the PC token, and the words on
  its probe were wrong. Fixed: the question is in SF-WORKER-ADMIN-TOKEN-1,
  and the part above is corrected.
- Note 3: new agent definitions with an old pasted prompt make each worker
  fail. The order (the prompt first) is in SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1
  and in `src/routines/README.md`.
- Note 4: two printed signs can become line breaks on a console with code
  page 437 or 850, and hidden tag characters passed. Fixed in the command.
  The same code pages have two more signs, at the bytes 11 and 12: they also
  end a line now.
- Note 5: `builder.md` names the failed `CI result` that arrives as a link.
- Note 6: `docs/architecture.md` names the second command, and its counts of
  tests and exported cmdlets are corrected.
- Mutation checks of this round: 21 applied, 21 caught. 11 are in the path
  of the module (the import by name, each part of the quoting, the
  conversion of a drive path and of a share path, the check and both its
  ends, the throw, the parameter), 1 in the answer of the start script, 7 in
  the text of a comment (each of the 4 signs, 3 for the hidden characters),
  1 in `builder.md`, and 1 in the decider prompt (below).
- Found in the merge of main: the new `decider.prompt.md` failed the test
  that reads each Markdown file under `src/`. The decider is no worker, and
  its prompt has its own rule for data. It is a named exception now, and a
  test holds it to that rule.
