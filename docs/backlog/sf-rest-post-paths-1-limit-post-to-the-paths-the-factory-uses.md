# SF-REST-POST-PATHS-1: Invoke-SfGitHubRest takes a POST to any repository path, and some POSTs change branches

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1 (review round 1). Kind: code.

> **Open board** | Stage 1: pieces | 38 | **SF-REST-POST-PATHS-1** | **The factory's one GitHub call takes a POST to any repository path, so a coding slip could merge one branch into another** |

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
