# SF-BUILDER-TESTS-BEFORE-PUSH-1: the builder agent file says to push also after a failed test, and asks for the test line of the end record

**OPEN.** Filed 2026-12-16 by SF-CLOUD-TEST-TOOLS-1. Kind: code.

> **Open board** | Open work | 135 | **SF-BUILDER-TESTS-BEFORE-PUSH-1** | **The builder agent file of the PC builders does not say what to do after a failed test, so a PC builder can keep its work back** |

## What it is

SF-CLOUD-TEST-TOOLS-1 (round 2 and its review, 2026-12-16) gave the cloud
worker prompt (`src/routines/cloud-worker.prompt.md`) two rules:

- Step 10, for a builder: run every test that it can run, after its last
  change and before the push. If a test fails, try to fix it. Then push,
  also when a test still fails, and end with `finished`. Never keep the
  commits back. CI fails on that head, and the step table sends the job
  back to a builder (design section 7, The test tools of a cloud worker).
- Step 11: the second line of the end record says what the tests did, in
  one of three forms: `Tests: passed.`, `Tests: failed.` or `Tests: not run.`.

The review of round 2 showed why a builder must not hold its work back. A
builder that does not push and ends with `failed` makes the job wait for the
owner (`Get-SfNextStep`, Building: "The builder stopped with an error."),
its commits are not on GitHub, and the round loop of a red head does not run.

A builder on the owner's PC gets no fixed prompt of the factory. It reads
the builder agent file that the bootstrap writes, from
`src/SoftwareFactory/Templates/bootstrap/agents/builder.md` (the
`agentFile` of `claude-code-pc-builder` and `copilot-cli-pc-builder` in
`work-types.catalog.json`). The Copilot cloud agent (`copilot-coding-agent`)
has no `agentFile` in the catalog. What it reads about tests is not
verified, and this item does not cover it.
That file says "Run the full test suite of the repository. It must pass."
and then "Commit and push the branch." It does not say what to do when a
test fails and the builder cannot fix it. A PC builder that reads "It must
pass" can stop with its work not pushed. It does not ask for the test line
in the end record.

CI still runs the tests after every push, and the guard takes the test
result only from `CI result`. So no unproven commit can merge.

The change is to the bootstrap templates, which other open branches also
touch. It was left out of SF-CLOUD-TEST-TOOLS-1 for that reason, and for
the scope freeze of 2026-12-16 (fixes, security items, and work the first
end-to-end run needs). Whether this item is needed before that run is the
owner's decision.

## What changes

- `builder.md` says the same rule as step 10 of the cloud worker prompt: if
  a test fails, try to fix it; then push and write the end record as the
  file says, also when a test still fails. Never keep the commits back.
- `builder.md` asks for the same second line of the end record as step 11 of
  the cloud worker prompt, in the same three forms.
- One fixture or one test holds the rule and the three forms in both files,
  so the two texts cannot drift (AGENTS.md section 1, item 7).

## What it must prove

- `tests/unit/Bootstrap.Tests.ps1` (or a new test file) asserts both rules in
  the builder agent file that the bootstrap plan writes, with a mutation check
  for each.
- A test holds the push rule and the three forms of the test line equal in
  `builder.md` and in `src/routines/cloud-worker.prompt.md`.
- `ConvertFrom-SfWorkerEndRecord` still reads only the first line of a
  builder's end record (already tested in `CloudWorkerRoutine.Tests.ps1`).
