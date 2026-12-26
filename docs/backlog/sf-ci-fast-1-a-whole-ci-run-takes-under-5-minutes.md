# SF-CI-FAST-1: a whole CI run on a pull request takes less than 5 minutes

**DONE 2026-12-25.** PR: fix/sf-ci-fast-1-a-whole-ci-run-takes-under-5-minutes.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-FAST-1** | 2026-12-25. **The tests do less work, each CI job runs 4 groups of them at once, and each system has 4 shares. The time of a CI run is computed, not measured** |

## What it is

The owner's target: one CI run, from its start to `CI result`, takes less than
5 minutes on Linux and on Windows. After SF-CI-BALANCE-1 it took 9.5 minutes
(run 51834372249), and 27.8 minutes before that (run 51825098706).

## What it must prove

- Every test that ran before still runs, by name, and proves the same.
- No time limit is looser, and no assertion is gone.
- An analyzer that fails, stops or does not finish still fails the run.
- `CI result` is the same text as before, and it accepts only full shares.
- The time of a CI run is less than 5 minutes, measured in CI. This change
  alone cannot prove it (below).

## Done (2026-12-25)

### 1. Less repeated work

A profile showed what the tests did again and again. Each fix is in the module
or in a tool, so a run on a PC and a real coordinator run are faster too.

- **The import of the module.** The loader listed all functions two times for
  each file. A file that holds only plain functions no longer needs that. An
  import takes 0.4 to 0.5 s, and it took 1.2 to 1.4 s (0.8 and 3.0 s for the
  first in a process).
- **The schema check.** `Get-SfSchemaProblem` is the one check of a text
  against a schema. A text that the schema accepted is not checked again. A
  refused text is checked each time. Six places had a check of their own.
- **The schema files.** `Read-SfFactorySchema` finds and reads each schema one
  time in a process.
- **The package tool.** It reads all files of the commit from one git process.
  Each file is still checked against its git id.
- **The merge call gate** of the tests asks for each type one time.

On main at 0443ab6e the files took 1473 s in one group. After the changes
above, without the schema file change, they took 1139 s. The coordinator tests
went from 409 to 276 s, and the package tests from 47 to 25 s. Then main grew
by about 1,000 tests, so later sums cannot be compared with these.

### 2. The whole machine

- PSScriptAnalyzer runs beside the tests, in a process of its own. Its result
  is shown after the tests. The run fails when it fails, when it stops with no
  verdict, or when it passes its limit. A share gives no report until the
  analyzer passed. The analyzer ends when the run stops.
- One rule gives the count of groups, `Get-SfDefaultTestGroups`: one group for
  each processor up to 4. A larger machine gets half of its processors, at
  least 4 and at most 6, which is the old rule. CI, a cloud session and a PC
  have the same rule, and `-Groups` overrides it. CI had 2 groups before.

Measured on commit 85b64fd4, on a Linux container with 4 processors and 16 GB,
with no other test run. Each is the full suite with the analyzer and the node
tests. Each run had 9980 passed, 0 failed, 3 skipped.

| Groups | Whole run | Least memory available |
|---|---|---|
| 2 | 664 s | 12295 MB |
| 3 | 429 s | 11298 MB |
| 4 | 364 s | 10621 MB |
| 2 again | 632 s | 12194 MB |

Main at 0443ab6e on the same machine: 770 s with 2 groups, its default, and
442 s with 4. **A PC with more than 4 processors is not measured**
(SF-TEST-GROUPS-LARGE-PC-1).

### 3. Even shares

- A heavy file is cut when it takes more than a sixteenth of all the time. It
  was an eighth.
- `tests/test-timings.json` has the times that CI is expected to need. They are
  computed: the times in the CI logs of 2026-12-25, times the change of each
  file on the container. With the times of the container alone, the heaviest
  group of Windows was expected to take 156 s before the last merge of main,
  and with these 137 s. The real times come from the first CI run (SF-CI-FAST-TIMES-1).

### 4. One more share on each system

Each system has 4 shares. With 3, every group of a share is as long as the
longest block, so that block never has the machine to itself. With 4, the
other groups of its share end earlier. A run has 10 jobs, and it had 8. Two
whole runs still fit in 20 jobs. In `ci.yml` only the two matrix lists and
their outputs changed. The `CI result` job is the same text, and it reads the
count of shares from the reports.

### The expected time of a CI run (computed, NOT measured)

The heaviest group of each share, at the speed that CI had with 2 groups:

| | Share 1 | Share 2 | Share 3 | Share 4 |
|---|---|---|---|---|
| Linux | 99 s | 156 s | 110 s | 109 s |
| Windows | 103 s | 154 s | 118 s | 119 s |

Share 2 sets the time. One block of the coordinator tests takes about 155 s
of it, and the other three groups take 84 to 106 s. A run is the start of the
job (up to 21 s), its set-up (up to 30 s on Linux and 45 s on Windows), the
heaviest group, and up to 10 s for `CI result`.

Four groups at once are slower than two: 1.12 times in the container. In CI
that number is not known. The table takes that number for as long as the other
groups run, and the CI speed of 2 groups for the rest of the block.

| Slower by | Linux | Windows |
|---|---|---|
| 1.12 | 3.8 min | 4.1 min |
| 1.5 | 4.4 min | 4.7 min |
| 1.7 | 4.8 min | 5.1 min |

So the margin on Windows is small when CI is much slower with 4 groups. More
shares do not help. What helps is to divide that one block, and another open
branch edits its file: SF-COORDINATOR-TEST-SPLIT-1.

### What the documents say

The session that coordinates the work read these pages on 2026-12-25. The
builder of this change could not open them.

- One share for each job of a matrix is a documented practice
  (docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/run-job-variations,
  playwright.dev/docs/test-sharding). `fail-fast: false` with one last job
  that needs every share is the shape of Playwright's example.
- CircleCI documents a split by the times of the run before
  (circleci.com/docs/guides/optimize/parallelism-faster-jobs/). Our times come
  from a file in the repository, so they become old. A run gives a warning.
- The maintainers of Pester advise against a split below the file for most code
  (issue 1270 of the Pester repository). So only the heaviest files are cut.
- Pester 6 has Run.Parallel, marked experimental
  (pester.dev/docs/usage/parallel). So the factory stays on 5.9.1.
- A cache for the set-up
  (docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching)
  can save about half a minute at most. It is not used.
- Limits: 20 jobs at once for a Free account, 40 for Pro, 60 for Team, and 256
  jobs in a matrix (docs.github.com/en/actions/reference/limits). The plan of
  the account is not known.
- Standard runners are free for a public repository
  (docs.github.com/en/billing/concepts/product-billing/github-actions). They
  have 4 processors and 16 GB
  (docs.github.com/en/actions/reference/runners/github-hosted-runners).

### Tests

- `SchemaCheck.Tests.ps1` is new. `Module`, `ModulePackage`, `RunnerAnalyzer`,
  `PesterParallel` and `PesterParallelParts` have new tests.
- The names of all tests, on main at 440d0143 and on this branch with that
  main in it: 11107 and 11152. Every old name is there but 8. Those are
  the tests of two rules that changed on purpose: the count of groups (7
  counts, now 9 counts) and how often the loader lists the functions.
- A test that starts the package tool has a limit of 120 s. It had none.

### Mutation checks

66 applied by the build, 63 caught. An earlier text said 67 and 64: one was
counted two times.

- **Loader, 17 applied, 15 caught.** Not counted as code that runs: loose code,
  a param block, a using statement, a #Requires line, a statement that is not a
  function, or any of them. A plain function takes a name that another file
  owns, keeps the case of its name, gets no owner, or is not recorded. The code
  of a function is not compared. No check for a missing function. A replaced
  function from before the load is accepted. The search finds no function
  definition, or no assignment. Two files define one name. Another load line.
- **Schema check, 15 of 15.** The key without its length, without its length
  and its schema, or without its JSON text. The compare ignores case. A refused text is kept, or an accepted
  one is not. An error with the answer True, or a refusal with no message, gives
  no problem. No limit of 200. The schema text is not kept, all schemas share
  one text, or the path does not come from the resolver. The decider input, the
  decider answer or the job facts answer is not checked.
- **Package tool and blob reader, 12 applied, 11 caught.** Not checked: the
  form of an id, the exit code of git, the type of an object, the digits of the
  size, the id in the answer, a short answer, the line end, the hash, extra
  bytes. An empty list goes on. The input of git stays open. Each file gets the
  bytes of the first one.
- **Analyzer beside the tests, 13 of 13.** The verdict is ignored, or the exit
  code replaces it. The time limit is ignored. A failed test does not fail the
  run, or ends it before the analyzer. The share report comes too early, or
  never. The output is not shown. A stopped run leaves the analyzer. The work
  folder stays. The analyzer does not watch its parent, does not run beside the
  tests, or runs for one file.
- **Count of groups, 5 of 5.** The least is 3, the most is 8, all processors on
  a large machine, more groups than processors, the processors not read.
- **Cut and shares, 3 of 3.** A cut at an eighth, or at a thirty-second. The
  output `share_4` of Linux is gone.
- **The merge call gate, 1 of 1.** It loses the names that it keeps for a type.

The 3 that survived change nothing that a caller can see. The independent
reviewer applied each one and agrees:

- the loader without its rule for the case of a name, which its table has too.
  Only a letter outside ASCII can show a difference, and there the rule refuses
  more;
- the loader without its check for a missing function: a missing function is
  never equal to one that is there, so the next check refuses it;
- the blob reader without its check for a short answer: the next read throws
  the same error.

### The independent review of 4da38f7d

The verdict was FIX FIRST: one defect in a test, and four notes. All are done.

1. **No test held the rule that a kept answer is never given for another
   schema.** The two schemas of the test had different lengths, and the key has
   the length. A key that lost only the text of the schema passed each test. The
   two schemas have one length now.
2. The limit of the kept texts was a count only. A pair of more than 100,000
   characters is not kept now, because the app reads a new snapshot each time.
3. A comment gave an old count of groups, and a help text gave a time with no
   source. Both are corrected.
4. The mutations have their names above.

Mutations of these fixes: 4 applied, 4 caught (the schema text not in the key,
no limit of characters, the limit one less, the schema not counted).

SF-BOOTSTRAP-PATH-CASE-1 is closed here: SF-CI-CALLED-FILES-1 had fixed it.
SF-BOOTSTRAP-FOLDER-CASE-1 is new, for the gap that stayed.

### The full suite at the end, and what did not run

On commit fef24bb8, with main at 440d0143 in it, two full runs with 4 groups
and nothing beside them: 11148 passed, 0 failed, 4 skipped each time, in 471 s
and 466 s. These cannot be compared with the table above: main has about 1,200
tests more.

After the fixes of the review, on commit 59c956c0, the reviewer ran the full
suite with 4 groups: 11150 passed, 0 failed, 4 skipped, in 439 s. The pull
request has the run on the last commit.

Not measured: fef24bb8 with 2 groups (the run was stopped before its end),
fef24bb8 with 3 groups, and main at 440d0143 with any count of groups. So
the time saved on the newest main is not known.

Both runs gave a warning: part 1 of the coordinator tests took 186 s and 182 s,
and the split planned 112 s and 120 s. The times are those expected of CI, so
they do not fit the container. The warning fails no run. It ends when
SF-CI-FAST-TIMES-1 is done, or the plan of CI is wrong too: only CI can say.

### Left as they are

Tests that wait on a real clock keep it: the 30 s limit of the sign-in read
(`PcToolSignIn`) and the 4 s waits of `AppServerStall`.

New items: SF-CI-FAST-TIMES-1, SF-TEST-GROUPS-LARGE-PC-1,
SF-TEST-SLOW-FILES-1. SF-CI-SPEED-1 and SF-COORDINATOR-TEST-SPLIT-1 stay open.
