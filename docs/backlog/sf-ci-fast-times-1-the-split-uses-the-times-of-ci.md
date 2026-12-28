# SF-CI-FAST-TIMES-1: the split uses the times of CI on both systems, and the CI time is measured

**DONE 2026-12-28.** PR: fix/sf-ci-fast-times-1-one-slow-machine-cannot-spoil-the-split.
Filed 2026-12-25 by SF-CI-FAST-1. Kind: CI, measurement.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-FAST-TIMES-1** | 2026-12-28. **The shares use the times of eight CI runs, and each system has 7 shares. Share 1 gets fewer tests, because the analyzer runs beside them** |

## What it is

SF-CI-FAST-1 made the tests faster and gave each CI job 4 groups. The time of a
CI run after it was computed, not measured. The computed time of the longest
job rests on one number that only CI can give: how much slower 4 groups at once
make each file than 2 groups.

`tests/test-timings.json` has computed times, and its `source` field says so.
Each is the time of the file in the CI logs of 2026-12-25, the larger of Linux
and Windows, times how much faster or slower the file became on one Linux
container since then. Two new test files have no CI time at all.

The work, after the first CI run of SF-CI-FAST-1:

- Read the logs of all the shares, of Linux and of Windows.
- Write the start to `CI result`, and the seconds of each job, into this item.
- Give the logs of 3 runs or more to `tools/Update-SfTestTimings.ps1` (below).
- Look if 3 shares, on Windows or on Linux, still reach the target. Each job
  more takes a place from another pull request.

## What it must prove

- One CI run from its start to `CI result`, measured: less than 5 minutes, or
  the job that takes longer and its cause.
- The plan of each share before and after the new times, and the seconds that
  each group then took in CI.
- The count of shares on each system, with the reason.
- One slow GitHub machine does not change the plan.

## What is built (2026-12-26)

On this day the tool was ready, and `tests/test-timings.json` still had the
computed times. The Done section has the new times.

### What was wrong

The tool kept the larger time of each file and block from all logs. In run
51995134978 the job "Gates and tests on Windows (3 of 4)" ran on a slow
machine. Its tests step took 1330 s, and 155 to 257 s in the other five runs.
The run passed. Its times would have become the plan of every later run.

### The rule

`Update-SfTestTimings.ps1 -RunPath` takes one folder for each run.

1. Each job is compared with the other runs of its system: for each test file,
   its time divided by the median time in the other runs, then the median of
   those. Each file counts one time, however many blocks it has. A job at 3 times or more is left out, by name.
2. Each file and each block gets the median of the runs that are left, for each
   system. For an even count it is the lower of the two middle times.
3. The larger of the two systems is written.

Why this rule:

- **The median** is enough for one slow machine among 3 runs or more.
- **Step 1** is needed for two slow machines among 3 runs, where the median is
  a slow one. It is also what names the machine. It cannot find 3 among 4. Then
  the one quick job is named, and the reader must look.
- **The limit of 3:** 47 of the 48 real jobs were at 0.70 to 1.51 times the
  other runs, and the slow one at 6.4 times.
- **The lower middle time:** a machine fault only makes a time longer. With 2
  runs, the quick one counts.
- **A speed factor on every job** (each time divided by the speed of its
  machine) was tried and is not used. The longest group was 257 s in place of
  258 s, as a mean of plans that did not know the run. That is no gain.
- **A file in parts** gets the sum of its blocks, so another cut in another run
  does not matter.
- **A file that only newer runs have** gets the median of those. The tool says
  the least count of runs, and which files have it. A file that only a slow
  machine ran keeps its old time, and is named.
- **One run alone** is written, with a warning that no slow machine can be
  found.

A log says its system, share, split and commit. It does not say its run, so
the folder does. The tool stops on two logs of one share, two commits or two
splits in one run, on one log in two runs, and on a log that does not say its
system, share or commit. `-LogPath` stays for the logs of one run, and stops
on the logs of two.

### The plan from the six real runs

The plan for the tree of main at 7a88fe7b, in seconds:

| Times from | All files | Even part of a group | Longest group | Parts |
|---|---|---|---|---|
| The file of today (computed) | 1839 | 119 | 153 | Coordinator 4 |
| The old rule, six runs | 8169 | 514 | 575 | Coordinator 2, CalledFiles 2, JobLabelRules 2, PesterParallel 3 |
| The new rule, six runs | 3117 | 199 | 218 | Coordinator 4 |
| The new rule, without 51995134978 | 3264 | 208 | 227 | Coordinator 4 |

The last two differ by 5%. For the files of 10 s or more, the median difference
is 1%, and the largest is 46%, for one file. To leave out another run in its
place gives totals of 3162 to 3252 s, and the same largest difference for two
of them. So the slow machine has no more effect than any other run. For the
files of 10 s or more, the old rule gave 1.1 to 8.4 times the time of the new
rule.

### Would the plan have been better?

For each run: the longest group of shares 1 / 2 / 3 / 4, in seconds, from that
run's own times. The split of each run was made again, and its id is the id in
the log. "Without this run" is the fair test: that plan did not know the run.

| Run | System | As it was | Old rule, six runs | New rule, six runs | New rule, without this run |
|---|---|---|---|---|---|
| 51974580077 | Linux | 250 / 227 / 152 / 184 | 290 / 235 / 333 / 315 | 185 / 227 / 192 / 227 | 203 / 227 / 229 / 193 |
| 51974580077 | Windows | 156 / 216 / 216 / 139 | 255 / 230 / 273 / 198 | 171 / 204 / 227 / 188 | 170 / 204 / 182 / 232 |
| 51975276116 | Linux | 187 / 182 / 181 / 197 | 272 / 210 / 277 / 286 | 169 / 201 / 191 / 185 | 162 / 182 / 199 / 185 |
| 51975276116 | Windows | 281 / 277 / 189 / 181 | 380 / 310 / 385 / 270 | 249 / 277 / 209 / 264 | 264 / 277 / 281 / 241 |
| 51992820328 | Linux | 170 / 301 / 199 / 388 | 321 / 250 / 456 / 412 | 278 / 301 / 248 / 219 | 290 / 301 / 240 / 217 |
| 51992820328 | Windows | 176 / 277 / 186 / 273 | 317 / 286 / 387 / 292 | 191 / 277 / 232 / 250 | 209 / 277 / 231 / 188 |
| 51993746832 | Linux | 193 / 307 / 160 / 238 | 256 / 248 / 422 / 293 | 183 / 307 / 211 / 204 | 197 / 307 / 237 / 221 |
| 51993746832 | Windows | 274 / 232 / 151 / 265 | 387 / 325 / 355 / 332 | 237 / 225 / 278 / 229 | 273 / 225 / 276 / 266 |
| 51995134978 | Linux | 176 / 217 / 162 / 263 | 249 / 219 / 326 / 373 | 174 / 217 / 188 / 206 | 167 / 217 / 177 / 197 |
| 51995134978 | Windows | 211 / 233 / 1306 / 232 | no meaning | no meaning | no meaning |
| 51998182763 | Linux | 263 / 236 / 245 / 271 | 285 / 294 / 363 / 407 | 271 / 236 / 265 / 230 | 224 / 236 / 265 / 295 |
| 51998182763 | Windows | 199 / 183 / 253 / 218 | 292 / 258 / 272 / 293 | 215 / 233 / 233 / 190 | 189 / 188 / 250 / 243 |

The mean of the longest group, without the Windows row of the slow machine:

| | As it was | Old rule | New rule, six runs | New rule, without the run |
|---|---|---|---|---|
| Linux | 279 | 380 | 254 | 258 |
| Windows | 260 | 345 | 258 | 263 |

So the new plan is about 8% better on Linux, and no better on Windows. The old
rule makes both much worse. What limits most runs is one part of the
coordinator tests: 201 to 307 s in five of the six Linux runs.
SF-COORDINATOR-TEST-SPLIT-1 divides them, so the times are written after it.

What these numbers cannot say: a file that moves to another share keeps the
time of the machine it ran on. One share of a new plan is then a mix of
machines. For the slow machine the mix has no meaning. The part of the set-up
of the coordinator tests is the mean of its parts.

### The CI runs, from their start to CI result

| Run | Minutes | Job that ended last |
|---|---|---|
| 51974580077 | 4.9 | Linux 1 of 4 |
| 51975276116 | 6.0 | Windows 1 of 4 |
| 51992820328 | 7.2 | Linux 4 of 4 |
| 51993746832 | 6.3 | Linux 2 of 4 |
| 51995134978 | 24.8 | Windows 3 of 4 (the slow machine) |
| 51998182763 | 5.2 | Linux 1 of 4 |

The target of 5 minutes was reached in 1 of 6 runs.

### The warnings of the runner

- **A late file:** with the new times, the 47 usual jobs give no such warning.
  The job on the slow machine would name two files at 1.25 times their scaled
  plan, because 60 s is little on that machine. This is computed: the times of
  the files are measured, and the plan is from the new times. So a file must now
  also take over one and a half times its plan. The real log of that job names
  two other files, with the times of today, at 1.8 and 2.1 times their plan.
  They are still named. A file of more than
  120 s is named later than before. With the times of today, a warning that is
  right stays: `Bootstrap.Tests.ps1` took 131 s, with a plan of 54 s.
- **A part that limits the run:** it stands in all 48 logs, and it is right.
  With the new times it stays (218 s, and an even part of 199 s), until the
  coordinator tests are divided. It is not changed.

### Tests and mutation checks

`TestTimings.Tests.ps1` is new. It had 37 tests before the review and has 54
now, and `PesterParallelParts.Tests.ps1`
has one more. With the old tool, the tests of the new way fail.

Mutation checks: 54 rules broken, 54 caught.

- **Rule, 17.** The upper middle time; times not sorted; a slow job kept; the
  limit lower, higher, or not at exactly 3; a job compared with its own run or
  the other system; times under 1 s used; the smaller or the last system taken;
  one median of both systems; a cut file keeps its whole time or that count; a
  gone block counts; no quick job named, or the quick job compared with the slow
  ones too.
- **Which run a log belongs to, 19.** Each stop taken away, one at a time; a
  share compared without its system; an unknown system accepted; the first of
  two systems taken; the blocks of a log not read.
- **What the tool says, 15.** Each line and each part of `source` taken away;
  the missing times of both systems put together; the line for one run given
  for a run on a PC.
- **Late file, 3.** Without the 60 s, without the one and a half times, and
  with less than that.

At first two were not caught. The test for times under 1 s could not fail, and
is corrected. A limit of 2.99 is as close to 3 as the test's own number, so
that check now uses 2.98.

### The independent review of 32ea251d

The verdict was FIX FIRST: 3 fixes and 5 notes. All are done here.

1. **The speed of a job was kept in a table by the name of its log, and the
   table ignores case.** On Linux, `a.log` and `A.log` in one run shared one
   entry: a slow job stayed in, or a normal one was left out. The speed is on the
   log itself now. The other tables have test files and blocks as names. The tool
   refuses two files that differ only in case, and the second of two such blocks
   gets " #2" in its name.
2. A comment of the runner said that the log of the slow job named a file that it
   did not name. It now says what is measured and what is computed.
3. The design said that the times come from several runs. That is true only after
   the refresh. It now says how new times are made.
4. **Each block counted as one test for the speed of a machine,** so one heavy
   file could outvote the others. Each file counts one time now. The six real
   runs give the same times to the last digit. A job with few files stays a
   limit: half of them slower can make it look slow. The help says so.
5. Five mutations were not caught. Each has a test now.
6. A file that some runs cut rests on the runs with block times only. The tool now
   says why, and names the runs that do not count.
7. "1.1 to 8.4 times" is said for the files of 10 s or more only.
8. A file or a block that rests on 1 run among others is a warning now. It names
   at most 10, and says how many more there are.

A gap from before is closed too: a Describe that no log has a time for is named,
when other blocks of its file have one. This holds for `-RunPath` and for
`-LogPath`.

Mutation checks of these changes: 29 rules broken, 29 caught. Five were not
caught at first, and got a test or a stricter one: a whole file counted with its
blocks too, the warning for 2 runs, the warning for 1 run when all rest on 1, a
file with no block time, and a run without the file. The 51 checks of this tool
from the first round were done again on the new code: 51 caught.

### What waited on 2026-12-26

SF-COORDINATOR-TEST-SPLIT-1 was merged on 2026-12-26 (main at 38e7547d). Two CI
runs have its new block names. Both passed. The seconds of each job, for shares
1 / 2 / 3 / 4:

| Run | Start to `CI result` | Linux | Windows | Linux tests, all files | Longest Linux group |
|---|---|---|---|---|---|
| 52025929350, the pull request | 337 s | 296 / 309 / 302 / 317 | 216 / 220 / 295 / 287 | 3981 | 298 |
| 52026589713, main | 337 s | 192 / 315 / 226 / 262 | 209 / 274 / 228 / 230 | 3244 | 291 |

- An even Linux group is 249 s in the first run and 203 s in the second. So in
  the second run the plan sets the limit, and not the work: the longest group
  took 88 s more than an even one. The new times can take away a part of that.
- No part of the coordinator tests limits a run now. The longest files of the
  second run are `PesterParallel` (199 s) and `RunnerAnalyzer` (193 s).

The steps:

1. Wait for 1 CI run or more after these two, so that there are 3. Do not use a
   run from before 38e7547d: it has the old block names, and the tool gives no
   warning when each block of a file has a new name.
2. Save the log of each job as `<folder>/<run id>/<any name>.log`, and run
   `./tools/Update-SfTestTimings.ps1 -RunPath (Get-ChildItem <folder> -Directory).FullName`.
3. Commit `tests/test-timings.json`, and measure the next CI run.
4. Say here the count of shares on each system, with the reason.
5. Run the full suite and the node tests, and get a review of the finished change.
   The review of the tool said SHIP on 7d1c0101. Main was merged in after it.

New item: SF-CI-SLOW-MACHINE-1, for a slow machine while a run is on.

## Done (2026-12-28)

### The eight runs

Each run is from after main at 38e7547d, and each passed. For its
"speed", the time of each file that a job ran whole is divided by the median of
that file in the eight runs of its system. The speed is the median of those
numbers. 1.00 is a usual machine, and 2.00 takes twice as long.

| Run | Start to `CI result` | Longest group | Slowest job | Its speed |
|---|---|---|---|---|
| 52025929350, pull request | 337 s | 298 s | Linux 4 | 1.22 |
| 52026589713, main | 337 s | 291 s | Linux 2 | 1.16 |
| 52325634843, pull request | 329 s | 284 s | Linux 3 | 1.16 |
| 52326738684, main | 348 s | 294 s | Windows 2 | 1.48 |
| 52332707369, pull request | 281 s | 220 s | Windows 1 | 1.08 |
| 52337545987, main | 352 s | 297 s | Windows 4 | 1.35 |
| 52340226689, pull request | 386 s | 330 s | Linux 1 | 1.40 |
| 52341459834, main | 402 s | 346 s | Windows 1 | 1.76 |

**Why the last two are the slowest: one slow machine in each.** They have the
same split. Linux share 1 took 330 s in the first and 202 s in the second.
Windows share 1 took 186 s and then 346 s. More tests are a small part.
`DeciderWorkflow` takes 38 s, and `JobPullRequest` and `ReviewerSourceMatch`
less. These three and `ReadWait` had no entry in `tests/test-timings.json`, so
their weight was a guess, and the split was less even.

No job reached 3 times the others, so the tool left none out.

### The new times

`tests/test-timings.json` has the median of the eight runs. Each of the 101 test
files of main has a time. `TestTimings.Tests.ps1` is new in this change, so no
CI log has it. It takes about 9 s on a container, and the split gives it the
median of the other files.

All files take 3225 s. The computed times said 1926 s.

### The count of shares: 7 on each system

The new times alone are not enough. The table is computed: 4000 runs, each with
the plan, the median times of each system, a speed for each job drawn from the
32 real jobs of that system, and 60 s for the start, the set-up and
`CI result` (39 to 61 s in the eight runs).

| Shares | A heavy file is cut at | Longest group | Middle run | 9 of 10 runs below | Longest run | Runs under 300 s |
|---|---|---|---|---|---|---|
| 4 | 1/16 | 227 s | 325 s | 395 s | 422 s | 17% |
| 5 | 1/16 | 202 s | 299 s | 342 s | 358 s | 53% |
| 8 | 1/16 | 202 s | 295 s | 340 s | 352 s | 58% |
| 6 | 1/24 | 150 s | 254 s | 295 s | 314 s | 97% |
| **7** | **1/28** | **133 s** | **229 s** | **262 s** | **284 s** | **100%** |
| 8 | 1/28 | 126 s | 211 s | 243 s | 255 s | 100% |

- **More shares need a finer cut.** With the cut of 1/16, one part of the
  coordinator tests sets the limit, and 8 shares are no better than 6. So
  `Get-SfPartCount` now has 1/28: 7 shares of 4 groups. A test compares that
  number with the shares of `ci.yml`.
- **6 shares** leave no room for new tests.
- **8 shares** are 18 s faster, and take 2 more places. A run has 16 jobs with 7
  shares: 15 at once, and then `CI result`. A Free account has 20 at once
  (https://docs.github.com/en/actions/reference/limits, read 2026-12-28). The
  most jobs at once in 18 runs of 2026-12-25 was 20, and jobs waited up to 272 s,
  so the account has that limit. Two runs at the same time need 30 places, so the
  second one waits and can pass 5 minutes (SF-CI-OVERLAP-1). None of the last 19
  runs overlapped another one.
- **The same count on both systems:** each has slow machines, and their times
  are almost the same (the files that run whole: 2393 s on Linux, 2272 s on
  Windows).

A machine that is 6 times slower, as in run 51995134978, still makes a run long
(SF-CI-SLOW-MACHINE-1). No test is cut, skipped or weaker, and the limit of a job
is still 30 minutes.

### Measured with 7 shares

The plan, in seconds of the longest group of each share, and the longest group
that the first run then had:

| | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| Plan before: 4 shares, computed times | 122 | 126 | 127 | 127 | | | |
| Plan of the first run | 104 | 118 | 119 | 118 | 118 | 119 | 118 |
| Run 52354275860, Linux | 170 | 96 | 133 | 133 | 112 | 162 | 139 |
| Run 52354275860, Windows | 238 | 99 | 165 | 173 | 129 | 161 | 173 |
| Plan now | 72 | 124 | 124 | 124 | 124 | 124 | 124 |

**The first run passed and took 313 s, so the target was not reached.** Windows
share 1 took 297 s, and no other job took more than 211 s. Share 1 was the slow
one on both systems. Its files took 1.57 times their time in the earlier jobs
with no analyzer on Linux, and 2.23 times on Windows. The middle of the other
jobs was 1.02 and 1.4. So share 1 was about 1.5 and 1.6 times slower than they were.

PSScriptAnalyzer runs beside the tests of share 1, and it is the likely cause. It
is not proven, and a slow machine can be a part. In the eight earlier runs share
1 had about twice the files, and the same number was 0.88 to 1.57 on Linux
(median 1.0) and 0.88 to 1.80 on Windows (median 1.14).

The plan had 60 s for the analyzer, measured when no test ran beside it.
`Get-SfGatesWeight` now has 210 s: half of the 413 s of files that share 1 had. The
number is chosen from one run. It is safe when it is too high: the longest group
of the other shares goes from 119 to 124 s only. By computation, with share 1 at
1.6 times, the middle run goes from 255 to 222 s, and the longest of 4000 from 306
to 254 s. At 1.3 times, the middle run goes from 228 to 222 s. The table of the
shares above does not have this effect.

**The second run, 52356158265, took 252 s and failed.** One test made a small
split of its own with the old 60 s in its numbers. It now has the numbers for 210
s, and it proves the same. The times are good: the longest job took 238 s, on a
machine at 1.94 times the usual time. Share 1 took 99 s on Linux and 128 s on
Windows.

The time of the last run is in the description of the pull request: to write it here
needs one more run.

### The independent review of 8117d73b

The verdict was FIX FIRST: 2 fixes and 5 notes, all in words. The code, the split
and the times held. The security pass had no finding.

1. The board line said that no slow machine makes a run pass 5 minutes. It now has
   the limit that was computed.
2. Runs that overlap no longer fit in 20 jobs. The measurement is above, and
   SF-CI-OVERLAP-1 is new.
3. The plan before and after is above. The comment of the Windows job names the
   cut too. The design says more exactly why there are 7 shares.
4. The table counts 3% for the set-up of a part. With 10 s for each part of the
   coordinator tests and 4 s for each other part, 7 shares give 230 s for the
   middle run and 286 s for the longest. The choice stays.

### Tests and mutation checks

`PesterParallelParts.Tests.ps1` has two more tests, one for each test job: the
cut has the count of groups that `ci.yml` has. The other numbers of that file
follow the new cut.

`PesterParallel.Tests.ps1` has one more: share 1 ends with the others when the
analyzer makes its tests 1.5 times slower.

Mutation checks: 6 applied, 6 caught.

- The cut at 1/16, and at 1/27.
- The analyzer at 60 s, and at 120 s.
- A matrix of 6 shares with the cut of 1/28.
- A share with no output in `ci.yml` (`CiResult.Tests.ps1` catches it).
