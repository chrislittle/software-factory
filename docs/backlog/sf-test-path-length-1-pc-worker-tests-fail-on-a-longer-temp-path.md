# SF-TEST-PATH-LENGTH-1: the PC worker start tests fail when the temporary folder path is longer

**DONE 2026-12-24.** PR: fix/sf-test-path-length-1-tests-pass-on-a-long-temp-path. Filed 2026-12-14 by SF-TEST-PARALLEL-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-TEST-PATH-LENGTH-1** | 2026-12-24. **The PC worker start tests pass when the temporary folder path is 40 characters longer than on the PC that measured the failure** |

## What it is

`tests/unit/PcWorkerStart.Tests.ps1` puts the root of the PC workers
(`SF_PC_WORKER_ROOT`) in Pester's TestDrive. The TestDrive is in the
temporary folder of the user who runs the tests. So the length of the clone
path in each test depends on the length of that folder path.

The factory refuses a clone path longer than 160 characters. On the PC that
measured it on 2026-12-14, the clone path in these tests is 149 characters.
SF-TEST-PARALLEL-1 first gave each group of tests a temporary folder of its
own, 29 characters deeper. The clone path became 178 characters, and 43
tests failed with "The path of the clone is 178 characters long, and the
limit is 160". SF-TEST-PARALLEL-1 removed the folder of its own.

A user whose temporary folder path is 12 or more characters longer gets the
same failures today. That is a fault of the tests, not of the factory.

## What it must prove

- The PC worker start tests pass when the temporary folder path is 40
  characters longer than on the PC that measured it: a test runs them with
  a deeper TMP and TEMP, or the tests use a worker root whose length does
  not depend on the temporary folder.
- The test of the path limit (`'r' * 160`) still fails the start for the
  right reason.

## Done (2026-12-24)

What changed (tests only: the limit of 160 and the product code are the same):

- `tests/unit/PcWorkerStart.Tests.ps1` no longer puts the worker roots in
  TestDrive. It makes one folder with a short name (`sfw-` and 8 characters)
  in the temporary folder. Each target of a test has a numbered root in it.
  The clone path is 41 characters shorter than before on every PC, or more.
- The folder is made with no `-Force`, so a folder that exists is an error,
  and two test runs never share one. `AfterAll` removes it. A run that is
  killed leaves it behind, as it leaves its TestDrive.
- The length still depends on the temporary folder path. The first proof of
  this item allows that. The tests must write under the temporary folder
  (writing-tests skill), so a fixed folder in another place is not possible.

Tests:

- New, in `tests/unit/PcWorkerFolder.Tests.ps1`: it runs the whole file
  `PcWorkerStart.Tests.ps1` in a child process. TMP, TEMP and TMPDIR name a
  folder with a path of 73 characters. The temporary folder path on the PC
  that measured the failure has 33 characters (149, less the 116 characters
  that the test and the factory added), and 73 is 40 more. The test also
  checks that the child used that folder and left no folder in it.
- Before the fix this test failed on Linux: 42 tests of the child failed,
  with "The path of the clone is 189 characters long, and the limit is 160"
  (149 and 40). After the fix, all 99 pass.
- The test of the path limit now checks the exact length in the reason.
- The new test adds one more run of `PcWorkerStart.Tests.ps1` to the suite:
  about 25 seconds on the Linux machine that built this item.

Mutation checks: 7 applied, 7 caught. The root in TestDrive again; no removal
of the folder; the limit check off; a wrong length in the reason; the child
with the usual temporary folder; a child folder that is not deep; one root
for every target (this one survived first, so a check for a shared root was
added). Not covered by a mutation: the missing `-Force`, because no test can
make two random names the same.

The other test files:

- No other test file starts a PC run, and only `Invoke-SfPcWorkerRun` checks
  the path limit. `PcWorkerFolder.Tests.ps1` calculates its folder lengths
  from its own root. `PcWorkerProcess.Tests.ps1` and `BootstrapRun.Tests.ps1`
  use no temporary folder.
- `PcWorkerScript.Tests.ps1`, `PcSessionVariable.Tests.ps1` and
  `PcToolSignIn.Tests.ps1` start real processes in TestDrive, with no check
  of the path limit.
- The whole Pester suite ran on Linux with TMPDIR set to a folder of 73
  characters: 5996 passed, 0 failed, 3 skipped. A look at the folder about
  three times a second found no path longer than 209 characters.

Not measured: no test ran on Windows for this item. The cause and the numbers
149 and 178 are from Windows, and the same length failed and then passed on
Linux. The usual limit of 260 characters for a path on Windows does not
exist on Linux, so the 209 above shows room, not a pass. The Windows job of
SF-CI-WINDOWS-1 will run these tests there.

Found on the way: the first full run of the suite failed 25 tests in other
files, because `pwsh` child processes stopped at their start. The likely cause
is a damaged startup file of PowerShell. A damaged file gives the same error, but
nobody read the file of that run. The next full run, with a
cache folder of its own, passed. It is filed as SF-TEST-PWSH-PROFILE-1.
