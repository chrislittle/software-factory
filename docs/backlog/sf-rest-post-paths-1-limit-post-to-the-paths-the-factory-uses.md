# SF-REST-POST-PATHS-1: Invoke-SfGitHubRest takes a POST to any repository path, and some POSTs change branches

**DONE 2026-12-24.** PR: fix/sf-rest-post-paths-1-post-path-list. Filed 2026-11-29 by SF-COORDINATOR-1 (review round 1). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-REST-POST-PATHS-1** | 2026-12-24. **The factory sends GitHub only the changes on one list, and refuses every other one before it leaves the computer** |

## What it is

`Invoke-SfGitHubRest` (`src/SoftwareFactory/Private/external/GitHubRest.ps1`)
takes PATCH and DELETE only for the coordinator's two path shapes
(SF-COORDINATOR-1). It takes GET and POST for every path under
`repos/<owner>/<repo>`. The GitHub REST interface has POST calls that change
branches; a POST that merges one branch into another is one (not verified
today against the documentation).

The factory's own POSTs are few: comments, labels, the bootstrap's tree,
commit, reference and pull request, the coordinator's new pull request
(`repos/<owner>/<repo>/pulls`, exactly that path; SF-COORDINATOR-2), and the
merge proof reads use GET only.
A list of the POST path shapes the factory uses, with every other POST
refused before `gh` runs, closes the gap. Each new POST then adds its shape
with a test.

## What it must prove

- The GitHub REST documentation pages read, with the date, for each POST
  path shape on the list.
- A Pester test for each allowed POST shape, and a test that a POST to any
  other path (a merge path among them) is refused before `gh` runs.
- The bootstrap and coordinator tests still pass.
- A mutation of the list makes a test fail.

Found again by SF-SECURITY-REVIEW-1 (SR-11), 2026-11-29: the review asks for the same list of POST path shapes in `Invoke-SfGitHubCall` too, which sends any method it is given (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Done (2026-12-24)

**What changed.** One list, `Get-SfGitHubWriteShape` in
`Private/external/GitHubRest.ps1`, holds every call that is not a GET.
`Test-SfGitHubRestCall` holds a call to one whole line of it.
`Assert-SfGitHubCallAllowed` throws, and names the list and the test file.
`Invoke-SfGitHubRest` and `Invoke-SfGitHubCall` both call it before `gh` runs.

**How much of SR-11 is here: all of it.** `Invoke-SfGitHubCall` now has the
same check for every method. PUT is possible only for
`repos/<owner>/<repo>/pulls/<n>/merge`, and `Invoke-SfGitHubMergeCall` did not
change. PATCH and DELETE keep their two shapes. In each, a last line break no
longer matches. In DELETE, a label name must also be escaped text, so it cannot
hold a query string.

**The list, with the caller of each line.** Every path starts with
`repos/<owner>/<repo>/`.

| Call | Caller |
|---|---|
| POST `issues` | `New-SfIntakeJobTicket`; `New-SfBootstrapPullRequest` (the control issue) |
| POST `issues/<n>/comments` | `Add-SfCoordinatorComment`, `Set-SfCoordinatorStatusComment`, `Add-SfTestRecordComment` |
| POST `issues/<n>/labels` | `Set-SfCoordinatorLabels` |
| POST `issues/<n>/assignees` | `Add-SfCopilotAgentAssignee` (through `Invoke-SfGitHubCall`) |
| POST `labels` | `New-SfGitHubLabel` (the bootstrap) |
| POST `pulls` | `New-SfCoordinatorPullRequest`, `New-SfBootstrapPullRequest` |
| POST `git/trees`, `git/commits`, `git/refs` | `New-SfBootstrapPullRequest` |
| POST `actions/workflows/factory-merge.yml/dispatches` | `Request-SfMergeWorkflowRun` |
| POST `actions/workflows/factory-test-record.yml/dispatches` | `Send-SfTestRecordDispatch` |
| POST `actions/workflows/factory-decider.yml/dispatches` | `Send-SfDeciderDispatch` |
| PATCH `issues/comments/<id>` | `Set-SfCoordinatorStatusComment` |
| DELETE `issues/<n>/labels/<name>` | `Set-SfCoordinatorLabels` |
| PUT `pulls/<n>/merge` | `Invoke-SfGitHubMergeCall` (through `Invoke-SfGitHubCall`) |

`tools/` and the app send no such call. A dispatch line names the exact
workflow file, so the factory can start no other workflow of the target.

**The documentation.** The network of the build session refused
docs.github.com (HTTP 403 from the proxy). So no page there was read, and the
bullet above that asks for the pages is met from another source of GitHub: its
OpenAPI description of the REST interface, github/rest-api-description at
commit 969698b, `descriptions/api.github.com/api.github.com.json`, read
2026-12-24. It holds each POST on the list and the PUT, with the address of
its page. The comments in `Get-SfGitHubWriteShape` give that address for each
line. It also holds "Merge a branch", POST
`/repos/{owner}/{repo}/merges`, with `base` ("The name of the base branch that
the head will be merged into") and `head`. So the call that this item names as
not verified is verified. "Sync a fork branch with the upstream repository",
POST `/repos/{owner}/{repo}/merge-upstream`, also changes a branch. The list
holds neither.

**Tests.** `tests/unit/GitHubRest.Tests.ps1`: each line sent through both
functions (the PUT line only through `Invoke-SfGitHubCall`, because
`Invoke-SfGitHubRest` does not take PUT; a test holds that); every line with a suffix, a prefix, a last line break, a query
string, another letter case, `.` and `..` parts and wrong numbers refused in
both; the merge paths, `git/refs/heads/x` and other known calls refused;
another spelling of a method; the refusal text. The test of
`Invoke-SfGitHubRest` puts a stand-in behind it, so it proves that function's
own check. One test reads every call in `src/` and `tools/` with the
PowerShell parser: a call that is not on the list fails, a call that the test
cannot read fails, and a line that no call uses fails. The old test "still
takes GET and POST on every repository path" is gone: it held the old rule.

**Mutation checks.** 39 applied, 39 caught, all in `Get-SfGitHubWriteShape`,
`Test-SfGitHubRestCall`, `Assert-SfGitHubCallAllowed` and the two callers:

- each of the 14 lines of the list removed (14);
- the start and the end of a line, and the end as `$` (3); the letter case of
  a line (1);
- the GET rule: its start, its end, its end as `$`, its letter case, and a
  compare with `-ceq` (5);
- the repository `.` and `..`, a dot in an owner, a number that starts with 0,
  the label `.` and `..`, `%2e`, and any text as a label (6);
- the dot of each workflow file name, and any workflow file (3);
- a line for the merges path (1);
- the last answer true, and the refusal that never throws (2);
- the check removed from each of the two functions (2); the method checked as
  given (1); a refusal that does not name the list (1).

The first run let one mutation through: a line with no start anchor, because
no test sent a method with a letter before it. Two cases (`XPOST`, and a line
before `POST`) now catch it.

**Found on the way.** GitHub now recommends another merge call. Filed as
SF-MERGE-ASYNC-1.

**Limits.** The list holds the method and the path, not the body. A POST to
`git/refs` can make a branch with any name that is not used.

### After main was merged in (2026-12-24)

SF-DECIDER-FIRE-1 came to main while this branch was open. It starts the
decider workflow with a new POST. The test that reads every call failed on it.
The list has the line now, with its test cases. **Mutation checks: 3 applied, 3
caught:** the line removed; the dot of its file name; a line for any workflow
file.
