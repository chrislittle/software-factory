# SF-TEST-ONE-FILE-PROMPT-1: a run of one test file can wait for the keyboard and never end

**DONE 2026-12-24.** PR: fix/sf-test-one-file-prompt-1-a-test-never-waits-for-the-keyboard. Filed 2026-12-24 by SF-APP-HONEST-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-TEST-ONE-FILE-PROMPT-1** | 2026-12-24. **A run of one test file fails with a message when a test asks for a value, and never waits for the keyboard.** |

## What it is

Measured 2026-12-24 on Linux, with PowerShell 7.5.4 and Pester 5.9.1:

- `./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/AppDemo.Tests.ps1`,
  started from a shell script, showed the prompt "Repository:" and waited. A
  time limit of 540 seconds stopped it.
- The same command with `pwsh -NonInteractive` and no keyboard input passed:
  26 passed, 0 failed.

The full suite does not show this: `tools/Invoke-SfPesterParallel.ps1` starts
each group with `-NonInteractive`. A run of one file runs in the caller's own
process, so a call with a missing mandatory parameter asks for it.

Not known: which test makes the prompt. A call of `Start-SfApp -Demo
-Repository` by hand gave an error and no prompt.

## What it must prove

- The test that makes the prompt is named, and no longer makes it.
- A run of one file that would ask for a value fails with a message, and does
  not wait. A test with a planted prompt shows it.

## Done (2026-12-24)

The cause, measured on Linux with PowerShell 7.5.4 and Pester 5.9.1:

- The test is "a demo session from New-SfAppServerSession needs no repository,
  and a real one is not a demo", in `tests/unit/AppDemo.Tests.ps1`. It called
  `New-SfAppServerSession` with no `-Repository`, and expected an error. In a
  session that is not `-NonInteractive`, PowerShell asks for the missing value.
- The run waited when its input stayed open, as a pipe and as a terminal. A
  time limit of 50 seconds stopped both. With an empty input the prompt ended
  at once, and all 26 tests passed.
- All 79 test files ran one by one on the old runner, not `-NonInteractive`
  and with an empty input. Only `AppDemo.Tests.ps1` wrote a prompt. A prompt
  whose output a test keeps for itself would not show in this search.

What changed:

- That test reads the parameter set of the function, and calls nothing.
- `tools/Invoke-SfTests.ps1` runs one file in a pwsh process of its own, with
  `-NonInteractive` and an empty input. Each prompt of PowerShell is an error
  with a message. A direct read of the console gets the end of the input.
- The output of Pester goes straight to the caller's console. The exit codes
  are 0 and 1, as before, and the process gets the same `-PesterVersion`.
- The process ends when the runner is killed, as the groups of
  `tools/Invoke-SfPesterParallel.ps1` do.
- A test that ended the whole process with exit code 0 made the old runner
  exit 0 with no verdict (measured). The run now fails and says so.
- A test no longer sees the variables or the breakpoints of the session that
  calls the runner, and it changes nothing there. A breakpoint set in
  that session does not stop in a test.
- The writing-tests skill has the trap. `docs/design.md` does not describe
  the test runner, so it did not change.

Tests: `tests/unit/RunnerOneFile.Tests.ps1` (new, 13 tests). It starts the
runner as a real process, with an input that stays open, no window and a time
limit of 120 seconds. On the old runner 8 of the 13 failed: 5 waited to the
limit. In a real terminal, by hand: the colours stay, `./` and `. ./` both
give exit code 1 on a planted prompt, the session still reads its own input
after it, and Ctrl+C ends the test process.

Mutation checks: 12 applied, 12 caught.

1. No `-NonInteractive`: 2 tests failed.
2. No empty input: 2 failed.
3. `-PesterVersion` not passed on: 1 failed.
4. The file runs in the caller's process: 10 failed.
5. Exit code 0 of the process read as a pass: 1 failed.
6. A failed process does not fail the run: 8 failed.
7. No line for a process with no verdict: 1 failed.
8. The process gives 0 on a pass: 5 failed.
9. No watch of the runner: 1 failed.
10. The watch waits in `WaitForExit`, so the process never ends: 11 failed.
11. `-Repository` of `New-SfAppServerSession` not mandatory: 1 failed.
12. The default parameter set of it is the demo: 1 failed.

Not measured: Windows. The code uses no Linux call, and the job of
SF-CI-WINDOWS-1 runs these tests there.

Found and filed: SF-TEST-FOLDER-INPUT-1, a run of a folder still waits when a
test reads the console directly.
