# SF-MERGE-PROOF-1: the coordinator builds the merge proof from GitHub, so the guard has something to read

**OPEN.** Filed 2026-11-28 by SF-GUARD-1. Kind: code.

> **Open board** | Stage 1: pieces | 14 | **SF-MERGE-PROOF-1** | **The guard exists, but nothing yet reads GitHub to give it a merge proof** |

## What it is

SF-GUARD-1 built the guard: it reads a merge proof
(`schemas/merge-proof.schema.json`) and answers allow or refuse. Nothing writes
that proof yet. The coordinator needs a reader in
`src/SoftwareFactory/Private/external/` (hard rule 2) and a pure builder that
turns what it read into the document:

- every check run named `CI result` on the head commit, and on the head of
  main, with every page read (a commit can have two: one from a push, one
  from a pull request);
- the review verdict of the current round, the security pass and the layer-2
  scan record, each with the commit it is for;
- every changed file of the pull request, every page, as `{path,
  previousPath}`: for a renamed file the old path too, from the rename field
  of GitHub's list of pull request files. That field is not verified from
  documentation here: a sandbox pull request that renames a file proves it.
  An empty list is Not known to the guard, so a failed read cannot look like
  "no file changed";
- the target's settings file as its JSON document (`settings`), as the target
  holds it. The guard reads it with `Read-SfTargetSettings`: the risky paths
  through `Test-SfRiskyPath`, and the trusted sources. The writer never makes
  its own list of risky paths or trusted sources;
- for each record, its source as GitHub gives it: the kind, the comment's
  login and its `performed_via_github_app` (or null);
- the merge base of the head and main;
- the labels of the job ticket;
- where the pause and the release stop live, and how they are read (neither
  has a home yet: decide it here, and change `docs/design.md` first);
- the item's version line and the version being worked on (SF-VERSIONS-1).

A read that fails writes null, never a guess (hard rule 13). A list that
stops after one page is not a complete read.

## What it must prove

- Each `CI result` run in the proof carries the GitHub App that made it (the check
  run's app), and the writer counts only runs made by GitHub Actions for the
  target's own CI workflow on main, so a branch that edits its workflow cannot
  make a `CI result` that always passes (security pass note on SF-GUARD-1).

- The proof carries whether the target's `CI result` job needs every other
  job of its workflow on the head commit, and the guard refuses when it does
  not (SF-CI-RESULT-NEEDS-1).

- A pull request that edits `.factory/settings.json` (for example, removes a risky
  path or adds a trusted source) is judged by the settings on main at
  `mainHeadCommit`, never by its own branch (test, and a sandbox run).

- Pester tests with the boundary mocked: each field null when its read fails,
  `found: false` when the read worked and found nothing.
- A list of more than one page is read in full, and a test fails when the
  second page is dropped.
- Every document the builder writes passes `merge-proof.schema.json`, and the
  guard reads it.
- In the sandbox: a pull request with two `CI result` runs on its head gives
  both runs in the proof.
- In the sandbox: a pull request that renames a file out of a risky path gives
  the old path in `previousPath`, and the guard asks for the security pass.