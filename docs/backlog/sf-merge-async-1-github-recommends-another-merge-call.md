# SF-MERGE-ASYNC-1: GitHub recommends another merge call than the one that the factory sends

**OPEN.** Filed 2026-12-24 by SF-REST-POST-PATHS-1. Kind: probe.

> **Open board** | Open work | 144 | **SF-MERGE-ASYNC-1** | **GitHub recommends its asynchronous merge call, and the factory sends the older one** |

## What it is

The merge call of the factory is PUT
`/repos/{owner}/{repo}/pulls/{pull_number}/merge` (`Invoke-SfGitHubMergeCall`).
GitHub's OpenAPI description of its REST interface
(github/rest-api-description at commit 969698b, read 2026-12-24) says of that
call: "We recommend using the asynchronous merge API instead. This endpoint
does not support stacked pull requests or merging with a merge queue."

The other call is PUT `/repos/{owner}/{repo}/pulls/{pull_number}/merge-async`.
The same description says:

- The body can hold `sha`, "SHA that pull request head must match to allow
  merge", and `merge_action`, one of `default`, `direct_merge` and
  `merge_queue`.
- HTTP 202 means that the merge "will run in the background". The answer has
  an id, and a GET with that id gives the result.
- The body can hold `bypass_rules`, "Whether to bypass repository rules that
  the authenticated actor is permitted to bypass". Its default is false.

The description names no end date for the older call. The factory needs no
change today. The boundary refuses the new call: it is not on the list in
`Get-SfGitHubWriteShape`.

## What it must prove

- A decision, in this file and in design section 5: the factory keeps the
  older call, or moves to the new one, with the reason.
- If it moves: a sandbox run that shows a refusal when the head moved after
  the guard read it, and the answer when a required check failed.
- If it moves: HTTP 202 is never read as merged, and `bypass_rules` is never
  sent as true, each with a test and a mutation check.
