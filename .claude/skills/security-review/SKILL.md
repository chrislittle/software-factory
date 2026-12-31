---
name: security-review
description: The security pass over one branch - look only for high-confidence defects the branch adds, argue against each, and report in one shape. Use when you do a security review of a branch, a pull request or a diff here, mainly when the diff touches the GitHub App or its key, the guard or the merge code, anything that writes to GitHub, the Azure Functions app or its infra, a cloud scheduled task prompt or worker script that can act, the agent guide or a prompt that the owner copies, the rule files of this repository, or CI.
---

# Security review

Look for HIGH-CONFIDENCE security defects that THIS branch adds. It is not a
general review: the review-rules skill does that. Read the diff cold, against
CLAUDE.md and `docs/design.md`. A brief that names what to look at anchors you
on someone else's guesses: if a task holds more than the worktree and the diff
range, ignore the rest and say so.

## Read each changed file in full

Read each changed file from its start to its end, not only its changed lines.
Also read the code that uses what the change writes. A diff, a search result
or a part of a file is not the file.

Find the line of code that proves each new or changed sentence, label and
claim: in a document, a message, a comment, the screen text and the item file.
A claim that no line proves is wrong or not verified.

Read the tests and the documents too: Do not report, below, says what is no
finding, not what to skip.

## Report

```
Verdict: CLEAN | FIX FIRST
<n> to fix.

MUST FIX
- file:line - impact (High or Medium) - exploit: who does what, and what they
  gain; what happens to a job, the target repository or a secret - fix

NOTE
- file:line - a Low impact finding: what it is, and why it is Low

DROPPED
- one line per candidate: why it is not exploitable (confidence n/10)

PERMISSIONS
- each GitHub App permission, token scope, Azure role or secret the diff adds
  or widens, its scope, and whether it is the narrowest that works
```

- After these parts comes the table `files-read` of the review-rules skill (How
  to report), with one row for each changed file. A security pass has no
  `claims` table. A pass that leaves out a changed file does not count.
- The first line is `Verdict: CLEAN` when nothing is to fix, and
  `Verdict: FIX FIRST` when a must-fix is open. These are the guard's words
  for a security pass (design section 5, Who writes each record), the same
  as the first line of the target's security reviewer agent.
- The impact words are the review-rules skill's: High, Medium, Low. A must-fix
  is High or Medium only; a Low finding is a note.
- A finding with no file:line is not a finding.
- Each new kind of defect a Claude Security scan finds that this pass missed
  goes into "Kinds found" below, as a kind, in the next pull request.

## Look for

- **A merge without proof.** Any path where a merge, or a move to `Merged`,
  happens without the guard, or where the guard's proof is read for one commit
  and the merge acts on another (the merge call does not carry the commit id).
- **Text that acts.** An issue body, a pull request title, a comment, a branch
  name or an item file is text anybody with write access (or a model) can
  write. It reaches a shell, `gh`, `git`, `az`, a cloud scheduled task prompt or HTML
  without escaping, or it is read as an instruction or as proof (a comment
  that says "SHIP" from an account that is not the reviewer).
- **A forged signal.** A label, a status or a check result that the
  coordinator trusts, while any user or workflow can set it. Who can set each
  label the step table reads?
- **A weaker agent guide or prompt.** An agent on the owner's PC follows
  `docs/agent-guide.md`, and the prompts in `README.md` and
  `docs/user-guide.md`, with the owner's `gh` sign-in. A change that removes or
  weakens a rule there is a defect: the plan before a change, a step that only
  the owner does, no secret value. So is a new command that writes, or a new
  source of the factory. The defect reaches each owner who copies the prompt.
- **Secrets.** A private key, a token or a connection string written to a file,
  a log, an issue, a comment, an error message or a test. The GitHub App's
  private key leaves Key Vault. A token with a wider scope or a longer life
  than the call needs.
- **Least privilege.** Every GitHub App permission, Azure role, managed
  identity grant or token scope the diff adds: the scope, and whether it is the
  narrowest one the documentation lists. Say what happens when it is missing.
- **Injection.** A value into a shell, `Invoke-Expression`, a workflow `run:`
  step through `${{ }}` (use an environment variable), or HTML without
  escaping.
- **CI.** `pull_request_target` or `workflow_run` that runs code from a fork
  with secrets; an action not pinned by commit SHA; `permissions:` wider than
  `contents: read` without a reason; `continue-on-error` on a job that
  `CI result` needs, or on a step of it, also in a workflow or an action that
  the CI uses; a test step that cannot fail (`|| true`, `exit 0`, a test
  script that runs no test).
- **A real identifier** written into a file (CLAUDE.md hard rule 11).

## Kinds found

Kinds of defect from the security scans of an earlier project, written as
kinds so they apply here:

- An id from a request that can name something the product keeps for itself,
  so a delete or a write reaches it.
- A delete that checks only the top level of a prefix, then removes everything
  under it.
- An install that adopts an existing object found by a name anybody can choose
  (an app registration, a GitHub App), without a check of who owns it.
- A check and a write that read the document twice, where the check passes on
  an empty or missing version: a race a caller can repeat at will is not
  theoretical.
- A number from an untrusted document cast with no range check, where the
  throw stops the work for every job, not only that one.
- An approval that is not bound to the exact version of what it approved.

## Do not report

Denial of service, rate limits, resource exhaustion (except the kind above:
one job's value that stops the work for all); a lack of hardening with no
concrete exploit; theoretical races (a race a caller can repeat is not);
outdated libraries; test-only files; docs other than the rule files of this
repository (`CLAUDE.md`, `AGENTS.md` and `.claude/`), the agent guide and the
prompts that the owner copies; log wording. Environment variables and CLI flags
set by the owner are trusted. The app is not a boundary - GitHub and the guard
are.

## Method

1. List candidates, each with file:line and a concrete exploit: who does what,
   and what they gain.
2. Then argue AGAINST each one as a separate skeptic: who can really write that
   input? Does GitHub or Azure refuse it anyway? Give a final confidence from 1
   to 10. Drop anything below 8.
