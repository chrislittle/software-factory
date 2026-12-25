# SF-CI-BALANCE-1: the CI shares are even, and the module loads fast

**DONE 2026-12-25.** PR: fix/sf-ci-balance-1-the-shares-are-even-and-the-module-loads-fast. Filed 2026-12-25. Kind: CI and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-BALANCE-1** | 2026-12-25. **The three CI shares have an even plan, the slowest test file runs in parts, and the module loads in about a third of the time** |

## What it is

The owner asked why 1 of the 3 CI shares takes so long, on Linux and on
Windows. Share 1 took 16.5 to 24.5 minutes. The others took 4 to 11.

Measured on 2026-12-25:

- **The slow share did not hold `Coordinator.Tests.ps1`.** In run 499
  (51788334370, main at 3c32b11d) that file was in share 2. The tests of share
  2 took 490 s on Linux and 521 s on Windows. The tests of share 1 took 1200 s
  and 1120 s.
- **Share 1 became slow in one step.** On main it took 488 s (Linux) and 712 s
  (Windows) at ed5c5540, and 1064 s and 1287 s at f5c43084. Only one file of
  that share had more than a few changed lines: `AppSnapshot.Tests.ps1`, with
  37 more tests. About 12 of them run `tools/Export-SfAppSnapshot.ps1`, and
  each run imports the module again.
- **An import of the module took 4.3 to 5 s.** After each part file, the loader
  asked for each function loaded so far: 47,517 questions for 112 files and
  683 functions, 7.0 s in a profile. One listing for each file took 0.33 s.
- **The times of the split were old.** 71 of 87 files had a time. The split
  planned 21 s for `AppSnapshot.Tests.ps1`, which took 80 s on the build
  machine.
- **`Coordinator.Tests.ps1` is the next limit.** It took 392.7 s of the run
  below, and one file ran in one process.

Not proven: why CI is slower than the build machine by so much. The same share
1 took 221 s there (Linux container, 4 cores, PowerShell 7.5.4). CI has
PowerShell 7.6.11. SF-CI-SPEED-1 has this question.

## What it must prove

- The loader refuses what it refused before, and its cost cannot become files
  times functions again. No test of that has a clock.
- No test is lost when a file runs in parts: the count of tests is the same,
  and each rule of the proof has a mutation.
- The three shares have an even plan, from the data of the commit alone.
- An old plan gives a clear warning, and a warning never fails a run.
- The time of one CI run on the pull request, by share.

## Done (2026-12-25)

**The loader** (`src/SoftwareFactory/SoftwareFactory.psm1`) lists the function
drive once after each part file, and parses each file once. The second and
later imports take 1.2 to 1.5 s, and took 3.6 to 4.3 s before. One refusal is
new. A part function whose name a global function had before the load was not
owned by its part, so a later file could remove it with no error. Now the
loader refuses that file. It also refuses two part files that both set one
global function that was there before the load. The loader on main refused
these two files only when the function was new. The rule is one rule: no part
replaces a function that another part set.

**The parts** (`tools/Invoke-SfPesterParallel.ps1`):

- A unit of the split is a file, or a part of a file. A file is cut when it
  has a measured time of 60 s or more, and more than one eighth of the time of
  all the files. The machine does not change the cut.
- The parser finds the blocks, so a new Describe is included by itself. A file
  with another top-level statement that could make tests runs whole.
- Each part runs in one Pester run of its own, with a line filter. It proves
  three things: the parser knows each block that Pester found, each block of
  the part ran all its tests, and no other block ran a test. The parent checks
  that each unit ran once.
- The split id covers the blocks of each part. A part counts as one file in
  the report of a share, so `.github/workflows/ci.yml` did not change.
- `tests/unit/Coordinator.Tests.ps1` did not change. It runs in 3 parts.

**The times.** A run with `-ShowTimings` also writes a line for each block of a
file that takes 30 s or more. In GitHub Actions a share writes these lines with
no switch. `tools/Update-SfTestTimings.ps1` reads the logs of several shares,
and writes the blocks to `tests/test-timings.json`. That file is measured
again, with all 90 files of 300dee65, before the later merges of main.

**The warnings.** A run says when more than a tenth of the units have no time,
when a unit took over 60 s more than planned at this machine's speed, and when
one unit is heavier than an even group. The branch gives none.

The second warning would not have named `AppSnapshot.Tests.ps1` on the build
machine: 80.4 s is 1 s under the limit there. At 5.4 times that speed, the
ratio of share 1 in CI, it does. The first warning also names the cause: 16 of
87 files had no time.

### The plan of each share

The planned seconds of `tests/test-timings.json`. "Longest group" is the
seconds that the group really takes on the build machine.

| | Before: planned | Longest group | After: planned | Longest group |
|---|---|---|---|---|
| Share 1 (with 60 s for the gates) | 329 + 60 | 239 | 387 + 60 | 207 |
| Share 2 | 389 | 436 | 447 | 246 |
| Share 3 | 389 | 286 | 447 | 223 |

The two groups of each share, planned: before 165.0 and 164.3, 194.5 and
194.4, 195.2 and 193.7; after 193.5 and 193.5, 223.5 and 223.6, 224.0 and
223.3. "Before" is main at 3dd4c5a7: its split, with the file times of the
full run in the next list. "After" is the three share runs in the next list.

### The runs on the build machine (Linux, 4 cores, PowerShell 7.5.4)

These runs of the branch are of the code at 300dee65, which has main at
3dd4c5a7. Files that main got later are not in the counts, and the split id is
of that commit only.

- Main at 3dd4c5a7, all files, 2 groups: 8953 passed, 0 failed, 3 skipped, 973 s.
- This branch, all files, 1 group: 9059 passed, 0 failed, 3 skipped, 1292 s.
  The difference is the 106 new tests. The new times come from this run.
- This branch, the 3 shares one after another, with `GITHUB_ACTIONS=true`:

| Share | Units | Passed | Skipped | Wall time |
|---|---|---|---|---|
| 1, with PSScriptAnalyzer | 31 | 2253 | 3 | 232 s |
| 2 | 31 | 3032 | 0 | 250 s |
| 3 | 30 | 3774 | 0 | 226 s |
| All | 92 | 9059 | 3 | |

All three reported the split 5ccef8c3c253 of 300dee65. 92 units are 89 whole files and 3
parts.

**The time in CI is not measured yet.** It is measured after the push.

### Tests

115 tests in `tests/unit/PesterParallelParts.Tests.ps1` (new), and 16 more in
`tests/unit/Module.Tests.ps1`. 21 and 4 of them came with the review. Five of
these plant two files whose names differ only in case. A file system that
ignores case cannot hold them, so there these five say that they are skipped. The tests run whole folders in a child `pwsh`,
in and out of GitHub Actions. The cost of the loader is proven by a count of
its listings, and by its syntax tree: no command runs in a loop inside the
loop over the files.

### Mutation checks

93 applied, 93 caught, before the review. The review section has the later ones.

- Loader, 17: each refusal removed; a removed function accepted alone, and a
  replaced one alone; the text compared, not the script block; a part function
  with a global name not owned; one question for each function again; each file
  parsed twice; no stop on an error while loading.
- The blocks and the cut, 27: each reason to run a file whole removed; the 60
  s, the one eighth, the rounding and the limit of blocks; the block times not
  used; an empty part; the blocks not in the split id.
- The proof and the run, 15: each of the three proofs removed, in the part and
  in the parent; a part that runs the whole file, runs twice, is left out, or
  has the name of the file; the variables of a group with common names.
- The times and the update tool, 19. The warnings, 15.

Seven mutations gave no failure at first. One rule of the cut was a second copy
of the rounding, so it is removed (2 mutations). The others have a test now.
One of these was an old gap: the test "refuses to load when a part file writes
an error" passed with no stop in the loader, because the runner sets the
global preference to Stop.

### Found on the way

- The first full run had 4 failures. A test of
  `CiContinueOnError.Tests.ps1` reads its own unset `$Job`, and it got the
  variable `$job` of the new loop in the group. The names of a group now start
  with `$sfGroup`, and a test holds that.
- Pester 5.9.1 runs a block that a line filter names, even when the block has
  `-Skip`. A file with `-Skip` on the line of a Describe is not cut.

### The independent review of f8df0fa5

The verdict was FIX FIRST: two defects, and five notes. All are done.

1. **A failing test file could be lost with exit code 0.** The tables of the
   split ignore case. So `A.Tests.ps1` and `a.Tests.ps1` became one unit, and
   the list of expected files came after that. Now `Get-SfSplitErrors`
   compares the units with the list of the folder, by exact text, and the run
   stops before any test with both names. It also checks that each block of a
   cut file is in exactly one part.
2. **The loader did not check one of `a.ps1` and `A.ps1` for scoped names.**
   The syntax trees were in a table by path. Now each tree is in a list, beside
   its file.
3. **A skipped test could run** when it ended on the line where the next
   Describe starts. A file runs whole when another command starts on the line
   of a Describe, or a `-Skip` or a splat stands there.
4. **A Describe that makes no test** passes in a whole file and fails in a cut
   file. This was measured, and the writing-tests skill says it.
5. **Two part files that set one global function** are refused. The refusal
   stays, and it has a test for both cases (see "The loader").
6. **The update tool took the logs of only some shares in silence.** It now
   warns with the name of each file and each part that no log has. It still
   writes.
7. **The figures of the runs** now name their commit.

The other tables of this branch were read for the same defect. The update tool
also had it: two test files whose names differ in case got one time. It now
stops. The names of blocks did not have it: `X` after `x` gets a name of its
own, and there is a test. The loader's tables of functions use names in lower
case, because PowerShell function names ignore case.

Mutations of the review fixes: 28 applied, and 26 caught at first. The two
others got a test each, and are caught. The earlier mutations of the loader and
of the blocks were run again on the new code, and all were caught. One of them
is gone: the rule for two Describe blocks on one line is now part of fix 3.

New item: SF-CI-SPEED-1, why a test takes so much longer in CI.
SF-COORDINATOR-TEST-SPLIT-1 stays open, with the new measurements.
