# SF-RETRY-1: the boundary retries a safe GitHub call, and never a call that can act twice

**DONE 2026-11-29.** PR: feat/sf-retry-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-RETRY-1** | 2026-11-29. **The boundary retries a safe GitHub call up to 3 times, and makes a new comment or the merge call once** |

## What it is

Design section 14.1 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Today the
boundary's general REST call (`src/SoftwareFactory/Private/external/GitHubRest.ps1`)
makes one `gh` call and throws on a failure. This item builds the retry rule
of section 14.1 in that one call:

- A GET, a label add, a label remove and a comment edit are retried at most
  3 times (at most 4 calls).
- The wait before a retry is the `retry-after` header. With
  `x-ratelimit-remaining` at 0, it is the time in `x-ratelimit-reset`. For a
  rate limit with neither header, it is at least one minute, then longer
  for each retry. For no answer or a 5xx, it is 2, then 4, then 8 seconds.
- Read GitHub's best-practices page again before the build
  (https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api;
  read 2026-11-29: "wait at least one minute" with neither header, back off
  exponentially, stop after a set number of retries). Check the 2, 4, 8
  second waits for a 5xx against it, and change design section 14.1 first
  if the page asks for more.
- A retry follows no answer, a 5xx, a 429, or a 403 for a rate limit. No
  other answer is retried (for example 404, 409 or 422).
- A new comment (POST), a new pull request (POST) and the merge call (PUT)
  are never retried. An error after such a call is Not known.
- At least 1 second passes between two writes.
- The merge command's own `gh` calls move behind this call.

The open coordinator branch (SF-COORDINATOR-1) changes `GitHubRest.ps1`.
Build this after it merges, or merge it in first.

## What it must prove

- Pester tests with the `gh` call mocked: a 502 twice, then an answer, gives
  3 calls; 4 failures throw; a failed comment POST gives 1 call; a 404, a 409
  and a 422 each give 1 call; a `retry-after` of 5 waits 5 seconds (the wait
  is mocked, so the test does not sleep).
- Two writes in a row have at least 1 second between them.
- The merge PUT is never retried, with a mutation that adds it to the safe
  list and fails a test.
- Each rule has its mutation check.

## Done (2026-11-29)

**What changed.**

- Design section 14.1 first. The build read GitHub's best-practices page
  and rate limit page again on 2026-11-29. Neither page says what to do for
  a 5xx or for no answer, so the 2, 4 and 8 second waits stay the factory's
  choice. The section now names the exact safe calls and the 60 second
  longest wait: a longer wait is not made, and the call fails at once. It
  also says that a paged read gives no headers.
- `Invoke-SfGitHubCall` (`Private/external/GitHubRest.ps1`) is the one
  place that runs gh. It retries a safe call at most 3 times, and it keeps
  1 second between two writes. A call that is not paged asks gh for the
  headers (`--include`).
- The pure rule is in `Private/retry/GitHubRetry.ps1`:
  `Test-SfGitHubCallRetrySafe` names the four safe kinds,
  `Get-SfGitHubRetryWait` gives the wait or no retry, and
  `ConvertFrom-SfGhAnswer` reads the status, the headers and the body.
  `Wait-SfGitHubSeconds` and `Get-SfGitHubClock` let the tests mock the
  wait and the clock, so no test sleeps.
- `Invoke-SfGitHubRest`, the merge call (`Invoke-SfGitHubMergeCall`),
  `Remove-SfJobLabel` and `Set-SfJobStatusCommentBody` go through the one
  call. The merge call is made once. `ConvertFrom-SfGhOutput` and
  `New-SfGhBodyFile` are removed.
- The call sites: BootstrapGitHub.ps1, CoordinatorGitHub.ps1 and
  MergeProofGitHub.ps1 already called `Invoke-SfGitHubRest`, so they get the
  retry with no change. FactoryReadyGitHub.ps1 came with main
  (SF-INSTALL-NOVICE-1) and ran gh itself for the branch protection read:
  `Invoke-SfGhReadAnswer` now reads the answer of the one call, and its
  tests mock the wait. AppSnapshotGitHub.ps1 is not on main. The comment in BootstrapGitHub.ps1 that said the general
  call takes only GET and POST now says what is true.

**Tests.** `tests/unit/GitHubRetry.Tests.ps1` (61 tests): a 502 twice, then
an answer, gives 3 calls and the answer; 4 failures throw after 4 calls; a
failed new comment, new pull request, new issue, new label and new
reference each give 1 call; the merge call gives 1 call for 502, 429 and no
answer; 404, 409, 422, 401 and 400 give 1 call; `retry-after` 5 waits 5
seconds; `x-ratelimit-reset` 30 seconds away waits 31; a rate limit with
neither header waits 60 seconds; a wait over 60 seconds is not made; two
writes have 1 second between them, the merge call too; the branch
protection read retries a 502 and gives the 403 answer as data; only
`Invoke-SfGitHubCall` runs gh in src/. The gh mock has a hard stop after 8
calls. MergeCommand.Tests.ps1: a label removal with 502 now gives 4 calls,
and 401 gives 1. GitHubRest, MergeCommand, BootstrapRun and InstallNovice tests mock the
wait for the whole file.

**Mutation checks: 34 applied, 33 caught, 1 equivalent.** Caught: the retry
limit 3 to 2 and 3 to 4; the longest wait 60 to 600; the write gap 1 to 0;
every POST safe; the merge PUT on the safe list; a label removal, a comment
edit and a GET each taken off the safe list; the safe list ignored;
`retry-after` ignored; the reset without its 1 second; the reset ignored;
the 60 second rate limit wait dropped; the 5xx waits 1, 2, 4; the "rate
limit" message ignored; `x-ratelimit-remaining` 0 ignored; every 403
retried; 429 not retried; 5xx not retried; no answer not retried; every
failure retried; no longest wait; no write gap; only POST a write; GET a
write; no `--include`; the last write time not kept; a label removal 404 as
a failure; the headers not read; the retry number not passed; the merge
call forced safe; the branch protection read back to its own gh call.
Equivalent: header names not lower-cased. The headers
table is a PowerShell hashtable, which compares keys with no case, so the
lower-casing changes nothing.

**Found on the way.** After a rate limit, the coordinator run goes on to
the next job and calls GitHub again while the limit holds: filed as
SF-RATE-PAUSE-1. SF-READ-WAIT-1 stays OPEN: it needs a job-status schema
change and a change to the coordinator run, which are not this item.

**Review round 1 (verdict SHIP at 4b9057a) and the merge of main with
SF-APP-LOCAL-1.**

- Main brought `AppSnapshotGitHub.ps1`, which ran gh itself.
  `Invoke-SfAppSnapshotRead` now reads through `Invoke-SfGitHubCall`. Its
  path must be a repository path. NotFound comes from the status 404, and
  the reason names the HTTP status, or says that GitHub did not answer,
  with what gh said. The answer's Said holds the error line and the body,
  never the header lines. `AppServerListener.ps1` runs no gh.
- Start-SfApp stops each request at its time limit. A retry wait inside the
  request could pass that limit, so the worker now sets the request's
  deadline (`Set-SfGitHubDeadline`) and clears it after the request. A
  retry wait that would end at or after the deadline is not made, and the
  read ends Not known first. Design sections 11 and 14.1 say so.
- The gate "only `Invoke-SfGitHubCall` runs gh" now also finds gh by a path
  (`& 'C:\tools\gh.exe'`), through a variable set from a value that names
  gh (`$c = 'gh'; & $c`), and through Start-Process or a .NET Start. Planted
  examples prove each form, and a script block call is left alone. It
  cannot see a name built at run time or set in another file.
- The AppSnapshot tests use HTTP 403 where they used 502: the tool imports
  the module again, so the wait cannot be mocked there, and a 502 is now
  retried. Their argument checks name the new form (`--method GET`,
  `--include`). AppServer and AppSnapshot tests mock the wait.
- Tests added: 11, in GitHubRetry.Tests.ps1 (now 72).
- Mutation checks: 10 applied, 10 caught: the deadline ignored; a wait to
  exactly the deadline made; the worker sets no deadline; the worker leaves
  it set; NotFound never set; the snapshot read runs gh itself; the
  snapshot path not checked; the no-answer reason without what gh said;
  Said with the header lines; the snapshot reason without the status.
- Filed SF-RETRY-OVERWRITE-1: a retried comment edit or label add can undo
  a change another writer made between the two calls, and whether a second
  add of a label sends a second `labeled` event is not measured.
