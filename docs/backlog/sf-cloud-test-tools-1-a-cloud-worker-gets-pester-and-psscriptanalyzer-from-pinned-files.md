# SF-CLOUD-TEST-TOOLS-1: a cloud worker gets Pester and PSScriptAnalyzer from two pinned files, and runs the tests before it pushes

**OPEN.** Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: code and sandbox run.

> **Open board** | Open work | 116 | **SF-CLOUD-TEST-TOOLS-1** | **A Claude cloud builder pushes code that it did not test, because it cannot install Pester or PSScriptAnalyzer** |

## What it is

The sandbox run of SF-WORKER-START-CLOUD-1 (2026-12-04) measured this: a
Claude cloud builder could not install Pester or PSScriptAnalyzer. The
proxy of the "Default" cloud environment refuses
`www.powershellgallery.com` (HTTP 403) and `www.nuget.org/api/v2`. So the
cloud builder pushed code that it had not tested. CI ran the tests after
the push.

Owner action 3 (`docs/owner-actions.md`) asks the owner to allow the
PowerShell Gallery in the network settings of the cloud environment. The
owner chose to try first a route that changes no network setting.

Design section 7 (How a worker starts), the place `anthropic-cloud`, and
`src/routines/README.md`. This item changes both, and the fixed prompt
`src/routines/cloud-worker.prompt.md`.

## The measurement (one cloud probe run, 2026-12-04)

One run of the cloud scheduled task `factory-sandbox-probe-test-tools` in
`factory-sandbox`, in the "Default" cloud environment:

| Address | Answer |
|---|---|
| `https://api.nuget.org/v3-flatcontainer/pester/5.9.1/pester.5.9.1.nupkg` | HTTP 200, 356144 bytes |
| `https://github.com/PowerShell/PSScriptAnalyzer/releases/download/1.23.0/PSScriptAnalyzer.1.23.0.nupkg` | HTTP 200, 15766431 bytes |
| `www.powershellgallery.com` | refused |
| `www.nuget.org/api/v2` | refused |
| The archive and codeload addresses of the Pester repository on github.com | HTTP 403 |
| api.nuget.org, for PSScriptAnalyzer 1.23.0 | HTTP 404 |

CI pins Pester 5.9.1 and PSScriptAnalyzer 1.25.0 (`.github/workflows/ci.yml`,
and `tools/Invoke-SfTests.ps1`).

## Measured from the PC (2026-12-04)

- The release file of PSScriptAnalyzer 1.25.0 is at the same address
  pattern:
  `https://github.com/PowerShell/PSScriptAnalyzer/releases/download/1.25.0/PSScriptAnalyzer.1.25.0.nupkg`.
  It answered HTTP 200, 14658674 bytes, after a redirect to
  `release-assets.githubusercontent.com`. The cloud probe read 1.23.0, not
  1.25.0, so the cloud answer for 1.25.0 is not measured.
- api.nuget.org has no PSScriptAnalyzer 1.25.0 (HTTP 404).
- The Pester file of api.nuget.org is the Chocolatey form of the package:
  the module is in its `tools` folder, not at the top. An extract of the
  whole file into the module folder gives no module that
  `Import-Module` finds. The `tools` folder, moved into the folder
  `Pester/5.9.1`, loads, and it ran one Pester test.
- The PSScriptAnalyzer file has the module at the top. Extracted into the
  folder `PSScriptAnalyzer/1.25.0`, it loads, and it lists 75 rules.
- `Expand-Archive` read both files with the file name extension `.zip`.

## The hash values and their sources

| File | SHA256 | Source |
|---|---|---|
| `pester.5.9.1.nupkg` | `1b18c45f1187f8a7b7a4de66b3fe7333a97d78efd1519c26029558fff432273a` | Measured only. Nobody publishes a SHA256 for this file: the Pester 5.9.1 release on GitHub has no files. The same download has the SHA512 that nuget.org publishes in its catalog entry for Pester 5.9.1 (`packageHash`, algorithm SHA512, 356144 bytes; read 2026-12-04). So the measured file is the file that nuget.org published. |
| `PSScriptAnalyzer.1.25.0.nupkg` | `14e634c828eb98efb9f40b2918ba90f139ed5eccdf663a2a747736d996995d60` | Published and measured. GitHub gives the value in the `digest` field of the release file (`sha256:...`, REST interface for the release `1.25.0`, read 2026-12-04 with no token). The download from the PC gave the same value. |

## What changes

- A cloud worker whose task runs Pester or PSScriptAnalyzer gets them from
  the two pinned addresses above, and from no other address or version.
- It checks the SHA256 hash of each file before it uses the file.
- It extracts each file into a new empty folder in the module folder of
  the current user, `$HOME/.local/share/powershell/Modules`. That folder
  is on `PSModulePath` by default on a system that is not Windows
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath,
  read 2026-12-04).
- Then it imports both modules at the pinned versions, as the check that
  the step worked.
- If a command of the step fails, the worker runs no test that needs the
  two modules. Its end record says on its second line that the tests did
  not run. It never says that they passed.
- No cloud environment changes in this item. The coordinating session
  updated the prompt of the sandbox cloud worker task on 2026-12-04, with
  the recipe of `src/routines/README.md`. The task stays disabled. This
  sentence is the record of that update.

## What it must prove

- Tests of the prompt: the two exact addresses, the two hash lines, the
  rule "never another address or version", and the failure rule. A
  mutation check for each.
- One live run in `factory-sandbox`: the cloud worker task, with the new
  prompt, gets both modules in the "Default" cloud environment, and the
  builder runs the tests of the sandbox before it pushes. The end record
  or the session log shows the test result. This run also measures that
  the proxy lets the 1.25.0 file through: the probe measured only 1.23.0.
- A live run in which a download or a hash check fails: the end record
  says that the tests did not run. A changed hash in a copy of the prompt
  in a probe task is enough.
- That `pwsh` in the cloud session finds modules in
  `$HOME/.local/share/powershell/Modules`. The step writes that folder as
  fixed text. Whether `pwsh` uses another user module folder when the cloud
  image sets `XDG_DATA_HOME` is not verified. The live run decides it. If
  the import fails there, the fallback is to ask `pwsh` for its user module
  path (the first entry of `PSModulePath`) and to extract into that folder.
- If the live run works, owner action 3 is not needed, and the owner can
  remove it.
- In the same live run (round 2): the session log shows a test run after
  the last change and before the push, and the second line of the end
  record is one of `Tests: passed.`, `Tests: failed.` or `Tests: not run.`.
  A run with a failing test that the builder cannot fix still pushes. Its
  end record says `finished` and `Tests: failed.`, and the failed
  `CI result` sends the job back to a builder.

## Built so far (2026-12-04)

Branch: `feat/sf-cloud-test-tools-1`. The item stays OPEN: the live cloud
run of "What it must prove" is not done. A builder session changes no
cloud scheduled task. The coordinating session updated the prompt of the
sandbox cloud worker task on 2026-12-04, after the review. The task stays
disabled.

**What is built** (design section 7, How a worker starts, changed first):

- Step 9 of `src/routines/cloud-worker.prompt.md`: one Bash command with
  the two pinned addresses and the two SHA256 values. Every line is joined
  with `&&`, so a failed download or hash check stops every later line.
  The version folders are made with `mkdir` with no `-p`, so each one is
  new. One `pwsh` line extracts both files, moves the `tools` folder of
  the Pester file into `Pester/5.9.1`, and imports both modules at the
  pinned versions. Each command of that line has `-ErrorAction Stop`.
- The failure rule: the worker reports the error, runs no test that needs
  the two modules, and does not run the step again. Step 11 puts
  `Tests: not run.` and the error message on the second line of the end
  record. The coordinator reads only the first line of an end record
  (`ConvertFrom-SfWorkerEndRecord`), so the second line changes no state.
- The rule "Never get Pester or PSScriptAnalyzer from another address or in
  another version."
- `src/routines/README.md`: the section "The pinned test tools", with the
  source of each hash and how to change a version.
- `docs/owner-actions.md`: owner action 3 is on hold while this route is
  tried.
- The steps after step 8 moved one number down: the task is step 10, the
  end record step 11. The step that gets PowerShell is not changed, so it
  is still the same as in the coordinator prompt.

**A dry run on the PC (2026-12-04).** The Bash lines of step 9, with the
module folder and the download folder moved to a scratch folder, ran in
Git Bash: both hash checks said OK, and the line printed
`Test tools: ready`. A new `pwsh` with that folder first on `PSModulePath`
loaded Pester 5.9.1 and PSScriptAnalyzer 1.25.0 from it. A second run
stopped at `mkdir` (the folders were there). A run with one changed hash
stopped at the check, and made no module folder.

**Tests.** `tests/unit/CloudWorkerRoutine.Tests.ps1`, 34 tests (11 new,
1 changed): the exact address and hash line of each tool, the versions
against CI and `tools/Invoke-SfTests.ps1`, `&&` on every line, the new
folders in the user module folder, the `tools` folder, `-ErrorAction Stop`
on each command, exactly two addresses, two hashes and two versions in the
step, the failure rule, the end record line, the order of the steps, and
the README sources. The test of the PowerShell step now expects exactly
three addresses in the prompt: the PowerShell file and the two tools.
Before the prompt changed, 11 of them failed for the right reason.

**Found by the full suite.** `CoordinatorRoutine.Tests.ps1` holds
`src/routines/README.md` to no version and no hash: only a prompt holds
them (SF-ROUTINE-PWSH-1). The first README text named both addresses.
Fixed: the README and the design name only the hosts and the source of
each hash. The README test now asserts the sentence "Only the prompt holds
the addresses, the versions and the hashes", and no hash in the README.

**Mutation checks.** 23 applied, 23 caught. The README rewrite got 2 more:
a hash in the README, and a README that says it holds the values. The
first 21: each address to another
version (2); each hash changed (2); each hash check removed (2); `;` in
place of `&&` after the Pester hash check and after the `pwsh` line (2);
`mkdir -p` for the version folders; another module folder; Pester from the
top of its package; no `-ErrorAction Stop` on the Pester import; another
Pester version in the import; a third address in the step; the "never
another address" rule removed; a failed step that runs the tests; a failed
step that runs again; `Tests: passed.` in the end record; the "never write
that the tests passed" rule removed; the step after the task; the README
source of the Pester hash.

**Left for the live run** (What it must prove, above): the two files
through the cloud proxy, the 1.25.0 file in particular; that the
`.local/share/powershell/Modules` folder works in the cloud session; the
failure path in a real run.

## Review round 1 (2026-12-04)

The independent review said FIX FIRST. Each finding, and what was done:

1. **A check that read nothing.** The test of the `pwsh` line removed the
   prefix `pwsh -NoProfile -Command "` with a replace. With `true` in place
   of `pwsh`, the replace matched nothing, and all 34 tests passed. Fixed:
   the test asserts that the line starts with that prefix and ends with
   `" &&`, and splits the commands between them.
2. **No test for the full path of `pwsh` in step 9.** The "Default" cloud
   environment has no `pwsh` on PATH, so without that sentence step 9
   always fails. Fixed: a test asserts the sentence.
3. **Step 10 did not say to use the full path of `pwsh`.** Step 3 says to
   use it in step 4 only, so the worker could run the tests with a `pwsh`
   that is not there. Fixed: step 10 now says "If step 3 printed a full
   path of `pwsh`, use that path in place of `pwsh` each time you run
   PowerShell." A test asserts it inside step 10.
4. **The module folder is fixed text.** Recorded, not built: a new line
   under "What it must prove", with the fallback if the live run fails
   there.

Tests now: `CloudWorkerRoutine.Tests.ps1`, 35 tests. The new step 10 test
failed before the prompt changed.

Mutation checks of this round: 4 applied, 4 caught. `true` in place of
`pwsh` on the extract line; no `-NoProfile` on that line; the step 9
sentence about the full path of `pwsh` removed; the step 10 sentence
removed. With the 23 of the first build: 27 applied, 27 caught.

## Built, round 2 (2026-12-16)

Branch: `fix/sf-cloud-test-tools-1-cloud-worker-tests-first`. The item stays
OPEN: the live cloud run of "What it must prove" is still not done. This
build session fired no cloud scheduled task and changed none.

**What was wrong.** Round 1 gave the cloud worker the test tools. Nothing in
the prompt made the worker run the tests before it pushes, or kept a push
back after a test failed. The end record had a test line only when step 9
failed. The sandbox run of SF-WORKER-START-CLOUD-1 (2026-12-04) is the
case: the builder pushed code that no test had read.

**What is built** (design section 7, The test tools of a cloud worker,
changed first):

- Step 10 of `src/routines/cloud-worker.prompt.md`: run the tests of the
  target before the push, after the last change, every test that the
  worker can run. After a failed test that it cannot fix, push nothing,
  and post the end record with `failed`. If no test failed, push. CI runs
  the tests again after the push. **Replaced by the review of round 2,
  below:** the builder now pushes also when a test still fails.
- The rule list: "Never push when the last test run failed." **Removed by
  the review of round 2, below.**
- Step 11: the second line of every end record says what the tests did, in
  one of three forms: `Tests: passed.` with the command, only when every
  test ran after the last change and passed; `Tests: failed.` with the
  names; `Tests: not run.` with the tests and the reason. A failed step 9
  is one reason.
- A failed step 9 still lets the worker push: the tests that need the two
  modules cannot run, and CI tests the push. That is the route of round 1,
  not changed here.
- `src/routines/README.md`, The pinned test tools: one paragraph on step 10
  and the test line. `docs/architecture.md` 3.13: the test count.

**Measured in a Claude cloud session (2026-12-16).** This build session ran
the ten Bash lines of step 9, as the prompt holds them, with `HOME` moved to
a scratch folder. Both downloads answered, both hash checks said OK, and
the lines printed `Test tools: ready`. A new `pwsh` loaded Pester 5.9.1 and
PSScriptAnalyzer 1.25.0 from that folder (75 rules). A second run stopped at
`mkdir`. A run with one changed hash stopped at the check and made no module
folder. In this session `XDG_DATA_HOME` is not set, and the first entry of
`PSModulePath` is `$HOME/.local/share/powershell/Modules`. **This is not
the proof of the item:** the environment of this session is not "Default".
It allows the PowerShell Gallery and the package registries. So the answer
of the "Default" proxy for the 1.25.0 file is still not measured. The image
of this session also had no `pwsh`: the session installed PowerShell 7.7.1
from packages.microsoft.com to run the tests.

**Tests.** `tests/unit/CloudWorkerRoutine.Tests.ps1`, 43 tests (8 new, 1
rewritten). The new tests read steps 10 and 11 with each line break made a
space, so a sentence is checked as the worker reads it. One new test runs
`ConvertFrom-SfWorkerEndRecord` on an end record with each of the three
test lines, and shows that the second line changes no result. The
rewritten test held the old sentence "If a command of step 9 failed, the
second line of the comment is `Tests: not run.`"; it now holds the reason
sentence of the new form. On the prompt of main, 7 of the tests failed for
the right reason.

**Mutation checks, under Pester.** 13 applied, 13 caught: the run-tests
sentence removed; the push line moved before the tests; "after your last
change" removed; a failed test pushed; the rule "Never push when the last
test run failed." removed; the CI sentence removed; "every test" weakened
to "the tests that you choose"; the `Tests: passed.` condition weakened; a
fourth form added; "Never write it when one test failed." removed; the
step 9 reason removed; "If no test failed, push your work." changed; the
end record reader made to read the last line in place of the first.

**Filed.** SF-BUILDER-TESTS-BEFORE-PUSH-1: the builder agent file of the PC
builders has neither rule. Its template is shared with other open branches.

## Review of round 2 (2026-12-16)

The independent review said FIX FIRST. The finding, and what was done:

1. **The rule "do not push after a failed test, end with `failed`" lost
   work and stopped the job.** `Get-SfNextStep`, state Building: a builder
   end record `failed` from the head it started on gives "The builder
   stopped with an error." and the job waits for the owner. The commits
   stayed only in the cloud session. The round loop of a pushed red head
   (Building: a failed `CI result` on the head starts a builder again; CI:
   a failed `CI result` goes back to a builder) did not run. The design
   never said this. **Fixed,** on the decision of the coordinating session
   (a technical call): keep the round loop, and never lose work.
   - Step 10 now has a reviewer line first: a reviewer or a security
     reviewer never pushes, gives its verdict, and goes to step 11. The test
     and push lines are a list for a builder only.
   - A builder runs every test it can after its last change, tries to fix a
     failed test, runs the tests again, and then pushes, also when a test
     still fails. "Never keep your commits back." CI fails on that head, and
     the step table sends the job back to a builder.
   - Step 11: a builder that pushed with a failed test finished its task, so
     its first line is the `finished` line. Its second line is
     `Tests: failed.` with the test names.
   - The rule "Never push when the last test run failed." is removed. Two
     rules replace it: "A builder never keeps its commits back because a
     test failed." and "A reviewer and a security reviewer never push."
   - Design section 5, the step table: a new Building row for a failed
     `CI result` on the pushed head (the code had it, the table did not).
     Design section 7, The test tools of a cloud worker: why the builder
     pushes, and what the job does for each test line. Design line "A
     builder writes it after its last push." (section 5) is still true, and
     is not changed. `src/routines/README.md`, `docs/owner-actions.md`
     action 3, `docs/architecture.md` 3.13 (45 tests) and the Building to
     Review row changed too.

**Verified in the step table.** A pushed red head goes back to a builder
before any reviewer starts only when the coordinator reads the failed
`CI result` at Building (`Get-SfNextStep.ps1`, Building:
`$ciHead.Result -eq 'failed'`). When CI has no result yet, the reviewers
start; the failed `CI result` then sends the job back at CI, or a fix
verdict does at Review. No unproven commit can merge. The review that this
costs is filed as SF-REVIEW-AFTER-CI-1. A CI failure keeps the round and has
no limit yet: SF-CI-FAIL-LIMIT-1 got a note.

**Tests.** `tests/unit/CloudWorkerRoutine.Tests.ps1`, 45 tests: the test
"step 10 pushes nothing after a test failed" is rewritten to the new rule,
with a comment that says why. New: the reviewer line and the builder list;
fix then push, and the old rule gone in every form; the CI sentence; the
`finished` line of step 11. On the prompt of round 2, 5 of them failed for
the right reason. `tests/unit/StepTable.Tests.ps1`, 3 new tests that pin
the loop the prompt names: at Building a failed `CI result` on the pushed
head starts a builder in the same round and no reviewer; at Building with
no CI result the reviewers start; at CI a failed `CI result` goes back to
a builder.

**Mutation checks, under Pester.** 13 applied, 13 caught: the reviewer
"may push"; the reviewer rule removed; the builder heading removed; the fix
line removed; "push only when no test fails"; "Never keep your commits
back." removed; the old rule put back; the CI sentence removed; a red push
ends with `failed`; the builder rule removed; the test lines moved after
the push line; the step table at Building blind to a failed `CI result`;
the step table at CI waits for the owner on a failed `CI result`. The
mutations of round 2 on the old push rule ("a failed test pushed", the
rule removed, "If no test failed, push your work." changed) checked text
that is now gone.

**Filed.** SF-REVIEW-AFTER-CI-1. SF-BUILDER-TESTS-BEFORE-PUSH-1 is
rewritten to the new rule: a PC builder also pushes and writes its end
record, and never keeps its work back.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 3 (blocks the main goal): a Windows target has no builder off the PC. `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target; the runner pool is Ubuntu (design line 3772); routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`); the PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`); the factory's CI runs on Linux only.
