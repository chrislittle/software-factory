---
name: writing-tests
description: How to write, run and mutation-check tests here so that a test can fail for the right reason - Pester 5 in tests/unit, the node tests in tests/js, the runner tools/Invoke-SfTests.ps1, the external-call guard, and the shapes of tests that cannot fail. Use when you write, change, run or review any test, a mutation check, or a gate.
---

# Writing tests

AGENTS.md section 5 holds the workflow (tests first, run one file, the full
suite once, mutation checks). This skill holds the traps.

## Running

- **Run the checks with `./tools/Invoke-SfTests.ps1`,** never a bare
  `Invoke-Pester`. It pins Pester to the version CI installs (a bare
  `Invoke-Pester` takes the newest installed, which may be another major
  version), and it PARSES THE PESTER INSTALL FIRST: a damaged install makes
  every test in a file fail with a parse error that names Pester source and
  nothing of yours.
- It fails a run on Pester's own verdict as well as its counts: a Describe
  that throws while Pester reads it runs only the tests found before the
  throw and says "0 failed". Any container error is a failure, and a run that
  found no test is a failure.
- One file: `./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/<File>.Tests.ps1`.
  The node tests: `./tools/Invoke-SfJsTests.ps1`.
- **Write new times of the split from 3 CI runs or more,** never from one: one
  slow GitHub machine spoils the logs of a run, and the run still passes.
  Save the log of each job as `<folder>/<run id>/<any name>.log`, then run
  `./tools/Update-SfTestTimings.ps1 -RunPath (Get-ChildItem <folder> -Directory).FullName`.
  Read what it says about slow machines and missing times before you commit
  `tests/test-timings.json`.
- A very heavy file runs in parts, one or more top-level `Describe` blocks in
  each (SF-CI-BALANCE-1). Give each its name first, as plain text, and put no
  loop, `if` or function at the top level: such a file cannot be cut. A
  `Describe` that makes no test (`-ForEach @()`) passes whole and fails cut.
- A full run has one group of files for each processor up to 4, with the
  analyzer beside them (SF-CI-FAST-1). So a test never runs on a quiet
  machine: a time limit in it must leave out the import of the module, and
  allow for four times the seconds of the file alone.
- **A test that starts a process gives it a time limit,** and stops it at the
  limit. A child that waits for input holds the group to its end.
- **A missing mandatory parameter asks for a value; it does not throw.**
  `{ Get-SfX } | Should -Throw` waited for the keyboard with no end
  (SF-TEST-ONE-FILE-PROMPT-1). The runner now gives every test
  `-NonInteractive`, where the same call throws. Read the rule from
  `(Get-Command Get-SfX).ParameterSets` instead of calling.
- **A test that matches which line follows which in a tool's output can pass
  here and fail in CI.** Pester writes `::group::Message` between a test's name
  and its error when `GITHUB_ACTIONS` is `true`, and a child process inherits
  that variable (SF-TEST-ONE-FILE-PROMPT-1). Start the child without
  that variable. Run each test that reads the output of a
  child Pester once with `GITHUB_ACTIONS=true`.

## The external-call guard

- A test file that loads the module dot-sources `tests/unit/_ExternalGuard.ps1`
  and calls `Block-SfExternalCalls` in its `BeforeAll`, AFTER every
  `Import-Module`. Each blocked command then throws a test error that names it.
- Mock the boundary function (`Private/external/`), not the raw command: the
  test then proves what the factory asks for, and stays the same when the
  boundary changes how it calls GitHub.
- A test that passes because a real GitHub or Azure call succeeded has
  verified nothing, and the next escaped call could be a merge.

## Tests that cannot fail

Each of these shapes has passed a broken change in an earlier project:

- **A loose bound that admits the defect.** "Fewer than eight reads" when the
  defect is exactly eight. Assert the exact number.
- **A span anchored on text that repeats.** Anchor on something unique; search
  for the end marker FROM the start index.
- **A condition rebuilt in the test** instead of driven from the source. Lift
  the real function, or read the real expression from the file.
- **A string written down twice.** Read the string from its source.
- **Matching the message rather than the guard.** The refusal sentence stays
  in the file when the `if` around it is disabled. Drive the function.
- **A stand-in script with a plain `param()`.** It drops an unknown argument
  in silence, so the caller can pass one that turns a check off and the test
  still passes (SF-CI-SHARD-1: `-TestsOnly` in the CI command). Give the
  stand-in `[CmdletBinding()]`, and assert the exact command.
- **The definition is not the use.** A name found anywhere in a file passes
  on the declaration while the code that uses it is gone. RUN it.
- **A test that reads a whole file matches its own comments.** Use
  `Get-SfCodeOnly` (`tests/unit/_CodeOnly.ps1`), never a line filter: a
  trailing comment on a line of code (`$x = $null # gh pr merge`) survives a
  line filter.
- **A test helper that leaves out an empty parameter.** `if ($c) { F -Cause
  $c } else { F }` hides what the real caller does: `$null` into a `[string]`
  parameter becomes `''`. Pass the exact value that the producer gives on
  the good path.
- **Pester cases that never bind.** `-ForEach` inside a `Describe` that also
  has `-ForEach` ran zero times with correct test names. Count what was
  asserted and fail on zero.
- **A check that reads nothing passes.** Every repository-wide test first
  asserts that it found files to check, and every matcher first proves it
  matches a planted example.
- **A branch that is always true**, and "null or empty", which cannot tell
  `@{}` from `$null` (an empty hashtable is TRUE).
- **Only one branch of a derived value tested** (`$kind = if (...) {a} else
  {b}`): mutate it to a constant and count the failures.
- **A rule twinned in JavaScript and PowerShell** has its boundary tested in
  one twin only: mutate each twin and run only its own tests.
- **A rule that compares several fields** where the tests change one: delete
  one `-and` term at a time.
- **A catch that skips as the safety rule** ("a failed read is unknown"):
  mutate the catch to "treat as passed" and run every touched file.
- **Hand-written test data for a document that has a schema** must have every
  required field of that schema; better, build it with the factory's own
  writer.
- **Test data must be able to disagree:** two jobs with the same commit id
  cannot show a guard that reads the wrong commit.
- A stand-in process id that a real process can have, while the code under
  test asks the real system about it. The test then fails by chance. Use an id
  that no process has. Spot: set the id to a live process with a child, and
  run the test.

## Mutation checks

- Run the tests on the code with NO mutation first, in the same way as the
  mutation runs. A test that already fails there makes every mutation look
  caught (SF-CI-FAST-1: a script with no `Stop` preference did that for 16
  mutations of the module loader).
- Commit first. Break one rule at a time, run its tests, restore in a
  `finally`, then `git status --short` must be empty.
- Check the mutation APPLIED (print "NOT APPLIED" when the text is not found;
  some files are LF and some CRLF) and that it MATTERED: a change to a comment,
  a change after the value is computed, or a replacement that does not parse
  proves nothing. A parse error ("0 passed, N failed" in seconds) is not a
  catch.
- A mutation after the gate it should skip is a no-op: put it on the gate
  condition itself.
- Two branches with the same return: the test must assert the difference.
- A survivor means a missing test, unless the mutation is equivalent (say
  why).
- Every refusal of the guard has its own mutation (CLAUDE.md hard rule 12).
- A mutation that removes a loop's limit can make the test hang, not fail
  (SF-COORDINATOR-1: two mutation runs hung for hours). Give every fake that
  a loop calls a hard call limit that throws and fails the test, and give
  each mutation run a time limit. A timeout is NOT a catch.

## Where tests write

- A test writes only under `$TestDrive` or the temporary folder. Never make a
  folder at the root of a drive, in a test or in a command.
- A scratch copy for a mutation goes under the scratchpad, in a folder named
  after your item ID in lower case, and you remove it after.
- A test removes each folder link that it makes, with no recursion. On Windows,
  Pester empties `$TestDrive` through a junction, and a loop of links ends in
  an error of memory.
- A git repository made in the `BeforeAll` of a file is removed in its
  `AfterAll`, with `Remove-Item -Recurse -Force`. The object files of git are
  read-only, and on Windows the last delete of Pester stops at the first one.
- A test sets each environment variable that its code reads. A cloud session
  has `GH_TOKEN`, and a CI job has none: a test passed in one and failed in the
  other. Run a new test file once with `env -u GH_TOKEN -u GITHUB_TOKEN`.
