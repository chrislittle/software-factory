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
- The output of Pester goes straight to the caller's console when nothing
  captures it. The exit codes are 0 and 1, as before, and the process gets the
  same `-PesterVersion`.
- The process writes its verdict to a file of its own in the temporary folder,
  as the groups do, and the runner removes the file. With no verdict the run
  fails and says so, whatever the exit code is.
- The process ends when the runner is killed, as the groups of
  `tools/Invoke-SfPesterParallel.ps1` do.
- A test that ended the whole process with exit code 0 made the old runner
  exit 0 with no verdict (measured). The run now fails and says so.

Trade-offs:

- A test no longer sees the variables or the breakpoints of the session that
  calls the runner, and it changes nothing there. A breakpoint set in
  that session does not stop in a test.
- A run whose output is captured gets that output as text. It also waits for a
  process that a test leaves behind and that still holds the output: 29 s with
  a planted `sleep 25`, and 2 s on the old runner (measured in the review).

The writing-tests skill has the trap. `docs/design.md` does not describe
the test runner, so it did not change.

Tests: `tests/unit/RunnerOneFile.Tests.ps1` (new, 9 tests). It starts the
runner as a real process, with an input that stays open, no window and a time
limit of 120 seconds. Before the review it had 13 tests: on the old runner 8 of
them failed, and 5 of these waited to the limit. The new tests for findings 1
and 3 failed on commit bdfea75. In a real terminal, by hand: the colours stay,
`./` and `. ./` both give exit code 1 on a planted prompt, the session still
reads its own input after it, and Ctrl+C ends the test process.

Mutation checks: 19 applied, 19 caught. The first 18 ran on commit 767093e, and
the runner did not change after it.

1. No `-NonInteractive`: 1 test failed.
2. No empty input: 1 failed.
3. `-PesterVersion` not passed on: 1 failed.
4. The file runs in the caller's process: 7 failed.
5. The preference of the session is not switched off: 1 failed.
6. The preference is switched off in the session itself: 1 failed.
7. The exit code decides, not the verdict file: 1 failed.
8. A run with no verdict passes: 2 failed.
9. No line for a process with no verdict: 2 failed.
10. No such line for exit code 1: 1 failed.
11. A failed process does not fail the run: 6 failed.
12. The verdict "failed" is not written: 2 failed.
13. The verdict "passed" is not written: 3 failed.
14. The verdict file is not removed: 5 failed.
15. No watch of the runner: 1 failed.
16. The watch waits in `WaitForExit`, so the process never ends: 6 failed.
17. `-Repository` of `New-SfAppServerSession` not mandatory: 1 failed.
18. The default parameter set of it is the demo: 1 failed.
19. The planted process keeps `GITHUB_ACTIONS`, with the variable set to true:
    1 failed.

No test covers that two runs at once get two verdict files. The name of the
file has a new GUID in it.

Not measured: Windows. The code uses no Linux call, and the job of
SF-CI-WINDOWS-1 runs these tests there.

Found and filed: SF-TEST-FOLDER-INPUT-1, a run of a folder still waits when a
test reads the console directly.

The independent review of commit bdfea75 said FIX FIRST. Its findings:

1. In a session with `$PSNativeCommandUseErrorActionPreference` set to true, a
   run whose tests all passed failed. Fixed: the runner starts the process in
   a scope with that preference off, and the session keeps its setting.
2. A test that ended its process with exit code 90 passed with no verdict.
   Fixed: the verdict comes from the file, and no exit code means a pass.
3. A test that ended its process with exit code 1 gave no reason. Fixed.
4. The sentence about the output was not exact. Fixed here and in the code,
   and the trade-off is named above.
5. The new test file was slow. The three prompts share one run now, and so do
   the two reads and the passing file. 9 tests start the runner 11 times,
   where 13 tests started it 14 times.

The re-check of commit 767093e said FIX FIRST, with one finding:

6. The test of the three prompts failed when `GITHUB_ACTIONS` is `true`, so CI
   could not pass. Pester then writes a group line between the name of a test
   and its error. Fixed: the planted process starts without that variable. The
   file passes with `GITHUB_ACTIONS=true` and `CI=true`, with `TF_BUILD=True`,
   and with none of them. The other patterns of the file each match one line,
   and `AppDemo.Tests.ps1` reads no output of Pester. The patterns of the
   prompt test also match the same output with CR LF line ends.

The trap of finding 6 is in the writing-tests skill. The branch adds entries to
two skills in `.claude/`, which is a risky path (AGENTS.md section 5), so it
gets the security pass.

The trap of finding 1 is in the powershell-traps skill. The same trap in the
GitHub boundary and in the runner of the node tests is filed as
SF-NATIVE-EXIT-PREFERENCE-1.
