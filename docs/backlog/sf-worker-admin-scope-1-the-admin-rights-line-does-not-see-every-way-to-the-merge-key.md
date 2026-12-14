# SF-WORKER-ADMIN-SCOPE-1: the line Worker admin rights does not see a write-role account, or the permissions Environments, Secrets and Variables

**OPEN.** Filed 2026-12-14 by SF-WORKER-ADMIN-TOKEN-1 (review round 1). Kind: probe and code.

> **Open board** | Open work | 121 | **SF-WORKER-ADMIN-SCOPE-1** | **The readiness line Worker admin rights reads one permission only: a write-role account gets Not known, and a token with Environments, Secrets or Variables still gets Passed** |

## What it is

The readiness line Worker admin rights (design section 13, The readiness
check; SF-WORKER-ADMIN-TOKEN-1) reads `GET repos/<o>/<r>/actions/permissions`
with the account that `gh` uses. The sandbox probe of 2026-12-11 measured
two answers: HTTP 200 for the owner's full OAuth token, and HTTP 403
"Resource not accessible by personal access token" for a fine-grained token
with no Administration permission. Two gaps are left:

1. **A write-role account.** An account that is a collaborator with the
   write role, and no admin role, gets some answer to that read. Nothing
   has measured it. If GitHub answers 403 with another message, the line
   says Not known for that account, and it has no way to say Passed. A
   worker that uses such an account would then wait for the owner on every
   readiness check.
2. **The other permissions.** Passed proves only that the token has no
   Administration permission. It does not prove that the token has no
   Environments, Secrets or Variables permission, which design section 5,
   The worker's token on the PC, also leaves out. What Environments, write
   lets a token change on the environment `factory-merge` (its branch rule,
   its admin bypass, its secrets) is not verified. If it can change the
   branch rule, a worker with that token can read the merge key while the
   line says Passed.

Both are about what this one read can see, so they are one item.

## What it must prove

- A sandbox probe records the answer of `actions/permissions` for an
  account with the write role only, with the GitHub response header
  `X-Accepted-GitHub-Permissions`. The line maps that answer to Passed or
  Missing with a Pester test and a mutation check, or the design says why
  it stays Not known.
- A sandbox probe, or a documentation page with the date it was read,
  says what a fine-grained token with Environments, write can change on an
  environment: its deployment branch rule, its admin bypass, its secrets.
- If that token can change the branch rule or read a secret, the
  readiness check reads a second answer that tells such a token apart, and
  the line Worker admin rights is Passed only when both answers say no. A
  Pester test and a mutation check for each answer.
- Design section 13, The readiness check, says what the line covers and
  what it does not, with a source for each fact.
