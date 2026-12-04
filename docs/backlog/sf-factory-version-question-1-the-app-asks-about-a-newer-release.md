# SF-FACTORY-VERSION-QUESTION-1: the app asks the owner one plain question when a newer factory release is ready

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: schema and code. Waits for the scope freeze to end (design section 14.10), for releases (SF-FACTORY-RELEASES-1) and for the judgement question document (SF-JUDGEMENT-QUESTIONS-1).

> **Open board** | Open work | 83 | **SF-FACTORY-VERSION-QUESTION-1** | **Nothing tells the owner that a newer factory release is ready for a target** |

## What is wrong

Design section 15, How a target learns of a newer release. Today an owner
learns of a change to the factory only if he reads the factory repository.

## What to build

- When the app snapshot is made, it reads the newest release of the
  factory, from the place that the module came from: the releases of the
  factory repository, or the PowerShell Gallery. The read lives in the
  boundary folder. The `app-snapshot` schema gets the pin and the newest
  release, with its version bump.
- If that release is newer than `factoryVersion`, and GitHub holds no
  answer for that version, Your actions shows one judgement question. Its
  text, its two choices and its recommendation are in design section 15.
- The recommendation is a rule on the kind of the release, from the change
  log. No model writes it.
- The app shows the change log lines between the two versions, and each
  "After the update" step. It shows no code.
- The owner's answer goes to the control issue, and names the version. The
  coordinator reads it. For "Update" it opens the update job
  (SF-FACTORY-UPDATE-JOB-1). For "Stay" nothing changes, and the question
  comes back only for a newer release.

## What it must prove

- A schema change of `app-snapshot`, with a sample, an entry in
  `docs/schema-changes.md` and a contract test.
- Pester tests of the compare: an equal version gives no question; a newer
  release gives one; a newer release with a recorded "Stay" for that
  version gives none; a release after that one gives one again. The test
  data has versions that sort wrong as text (0.9.0 and 0.10.0).
- A Pester test: a failed read of the releases is Not known, and the app
  never says that the target runs the newest release. A mutation check of
  that catch.
- A Pester test of the recommendation for each row of the table in design
  section 15, and a mutation check for each row.
- A Pester test: an answer from an account that is not an owner, or an
  answer through a GitHub App, is not an answer (design section 4, The
  control issue).
- A kill-resume test: two coordinator runs after one "Update" answer open
  exactly one update job.
- node tests: the dialog shows the two choices and the recommendation;
  Cancel and Escape write nothing (CLAUDE.md hard rule 10).
- One fixture in `tests/fixtures/` holds the module and the app to one
  text of the question.
- Each sentence passes the owner-words rules.
- Not verified, and measured here first: whether the read of the newest
  release works with the owner's `gh` sign-in for a private factory
  repository.
