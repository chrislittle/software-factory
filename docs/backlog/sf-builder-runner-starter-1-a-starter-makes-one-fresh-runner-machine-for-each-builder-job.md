# SF-BUILDER-RUNNER-STARTER-1: a small starter makes one fresh runner machine for each builder job, and its credential stays in Azure Key Vault

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: design and code, with Azure resources. It needs the owner's go-ahead for any Azure deployment.

> **Open board** | Open work | 127 | **SF-BUILDER-RUNNER-STARTER-1** | **Nothing makes the fresh machine for each job of the owner's builder-only runner pool, so the Copilot cloud agent of a private target has no runner** |

## What is wrong

The owner decided on 2026-12-14 that on a private target with no paid
minutes, the Copilot cloud agent runs on the owner's builder-only pool of
ephemeral single-use self-hosted runners (Ubuntu x64), never on the CI
runners (design section 7, Where builders run by default, host 2). The
design gives that pool a small starter:

- It makes one new machine for each job.
- It registers the machine with a one-time registration token, and the
  runner takes one job.
- After the job, the runner removes itself and the starter deletes the
  machine.
- Its credential is the only standing credential of the pool. It is kept
  in Azure Key Vault, and never on a builder machine.

Nothing of this is built. Which GitHub registration method gives a
single-use runner, and which GitHub permission the starter needs, is not
verified (SF-COPILOT-RUNNER-PROBE-1 records both).

## What it must prove

- The design first: section 7 and section 9 name the starter, where it
  runs, what starts it, its credential and the narrowest GitHub permission
  that works, each with a source and a date.
- Every call to GitHub and Azure lives in the boundary folder (CLAUDE.md
  hard rule 2). Pester tests mock it, with a mutation check for each rule.
- The starter is idempotent (CLAUDE.md hard rule 3): a second start for one
  job makes no second machine. A kill-resume test proves it.
- A machine that the starter cannot delete waits for the owner: the job
  waits with a reason that names it. It is never left in silence.
- No secret reaches a builder machine, a log, an issue or a comment. A test
  checks what the machine gets: the one-time registration token only.
- The runner labels come from the settings file (SF-SETTINGS-BUILDER-RUNNER-1),
  and the starter refuses a label that a CI workflow names.
- A sandbox run in `factory-sandbox` after the owner's go-ahead: one job,
  one machine made, the runner removed, the machine deleted. The record
  names no subscription, tenant or machine.
