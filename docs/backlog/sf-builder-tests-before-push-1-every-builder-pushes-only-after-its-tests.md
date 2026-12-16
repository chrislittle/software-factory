# SF-BUILDER-TESTS-BEFORE-PUSH-1: the builder agent file says no push after a failed test, and the test line of the end record

**OPEN.** Filed 2026-12-16 by SF-CLOUD-TEST-TOOLS-1. Kind: code.

> **Open board** | Open work | 135 | **SF-BUILDER-TESTS-BEFORE-PUSH-1** | **Only the cloud worker prompt forbids a push after a failed test; the builder agent file does not** |

## What it is

SF-CLOUD-TEST-TOOLS-1 (round 2, 2026-12-16) gave the cloud worker prompt
(`src/routines/cloud-worker.prompt.md`) two rules:

- Step 10: run every test that the worker can run, after its last change and
  before the push. After a failed test that it cannot fix, push nothing. The
  rule list says "Never push when the last test run failed."
- Step 11: the second line of the end record says what the tests did, in one
  of three forms: `Tests: passed.`, `Tests: failed.` or `Tests: not run.`.

A builder on the owner's PC gets no fixed prompt of the factory. It reads
the builder agent file that the bootstrap writes, from
`src/SoftwareFactory/Templates/bootstrap/agents/builder.md` (the
`agentFile` of `claude-code-pc-builder` and `copilot-cli-pc-builder` in
`work-types.catalog.json`). The Copilot cloud agent (`copilot-coding-agent`)
has no `agentFile` in the catalog. What it reads about tests is not
verified, and this item does not cover it.
That file says "Run the full test suite of the repository. It must pass."
and then "Commit and push the branch." It does not say what to do when a
test fails and the builder cannot fix it. It does not ask for the test line
in the end record.

So the rule is in one place, and its siblings do not have it. CI still runs
the tests after every push, and the guard takes the test result only from
`CI result`. So no unproven commit can merge. The gap costs a CI run on
code that a builder knew was red, and the owner cannot see on the job
ticket what the builder's own test run said.

The change is to the bootstrap templates, which other open branches also
touch. It was left out of SF-CLOUD-TEST-TOOLS-1 for that reason, and for
the scope freeze of 2026-12-16 (fixes, security items, and work the first
end-to-end run needs). Whether this item is needed before that run is the
owner's decision.

## What changes

- `builder.md` says: after a failed test that you cannot fix, do not push;
  post the end record with `failed`.
- `builder.md` asks for the same second line of the end record as step 11 of
  the cloud worker prompt, in the same three forms.
- One fixture or one test holds the three forms in both files, so the two
  texts cannot drift (AGENTS.md section 1, item 7).

## What it must prove

- `tests/unit/Bootstrap.Tests.ps1` (or a new test file) asserts both rules in
  the builder agent file that the bootstrap plan writes, with a mutation check
  for each.
- A test holds the three forms of the test line equal in `builder.md` and in
  `src/routines/cloud-worker.prompt.md`.
- `ConvertFrom-SfWorkerEndRecord` still reads only the first line of a
  builder's end record (already tested in `CloudWorkerRoutine.Tests.ps1`).
