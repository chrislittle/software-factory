# SF-ACTIONS-HOST-IDENTITY-1: any workflow in the target can write as the GitHub Actions coordinator

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 42 | **SF-ACTIONS-HOST-IDENTITY-1** | **A workflow in a job branch can post a comment that the GitHub Actions coordinator trusts as its own** |

## What it is

Design section 14.5: on the GitHub Actions host the coordinator writes with
`GITHUB_TOKEN`, so its comments and labels carry `github-actions[bot]`. The
settings file names that login as the coordinator's trusted source. Every
workflow run in the target writes with the same login. A builder can add a
workflow file in its job branch that runs on `push`, and that run can post a
worker start record, a status comment or a lock line that the coordinator
reads as its own. A workflow on `pull_request` from a job branch in the same
repository can post as `github-actions[bot]` too.

A `workflow_dispatch` run on a branch takes that branch as its ref. The
template's job condition skips it unless the ref is the default branch
(SF-ACTIONS-HOST-1 review finding 2). If the run uses the branch's workflow
file (the events page does not say; not verified), a branch that changes
the file can remove that condition or change the concurrency group. Such a
run of a branch's workflow takes no lock: it can act on a job while the
coordinator workflow on the default branch acts on it too.

On the routine host the coordinator's comments carry the owner's account,
which a builder cannot use. So this host trusts less, and the factory must
decide how much:

- the coordinator writes with the GitHub App's installation token instead
  (its own login), which needs a protected secret (SF-ACTIONS-HOST-MERGE-1);
- or the coordinator checks the run that wrote each comment (a workflow run
  on the default branch), if GitHub gives that link; not verified;
- or the guard and the merge command never take a coordinator comment as
  proof, and the design says which reads trust it.

Whether a forged coordinator comment can lead to a merge is not traced: the
guard reads the reviewer's verdicts by their own trusted sources.

## What it must prove

- The design names what the coordinator trusts on this host, with its
  source.
- A test: a comment from `github-actions[bot]` written by a run that is not
  the coordinator workflow on the default branch counts for nothing, or the
  design says why it does not matter; with a mutation check.
- A probe in `factory-sandbox`: a workflow on a branch posts a comment, and
  the coordinator's reads show what they do with it.

Found again by SF-SECURITY-REVIEW-1 (SR-01), 2026-11-29: on the GitHub Actions host the coordinator's source is `github-actions[bot]`, which any workflow on any pushed branch can use (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
