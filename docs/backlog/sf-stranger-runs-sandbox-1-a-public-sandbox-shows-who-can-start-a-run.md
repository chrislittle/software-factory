# SF-STRANGER-RUNS-SANDBOX-1: a public sandbox shows who can start a coordinator run, and what the comment limit stops

**OPEN.** Filed 2026-12-24 by SF-STRANGER-RUNS-1. Kind: probe.

> **Open board** | Open work | 145 | **SF-STRANGER-RUNS-SANDBOX-1** | **No sandbox run has measured the new condition of the coordinator workflow, or the comment limit** |

## What is not measured

SF-STRANGER-RUNS-1 tests the condition with payloads that the tests write
from GitHub's published description. docs.github.com was not open to that
session. Another session of this work read the pages that design sections 13
and 14.5 name, on 2026-12-24. These facts are not measured:

1. The author association of a comment by the owner, by the cloud builder
   through the GitHub App `claude`, by the decider GitHub App, and by a
   member whose organization membership is private. Also `comment.user.type`
   of each GitHub App: the field is optional in GitHub's published webhook
   description (`@octokit/openapi-webhooks-types` 12.2.1), and the condition
   skips the job for a bot's comment that has no type and no association that
   counts.
2. That a job which its condition skips takes no place in the concurrency
   group of the workflow, and uses no minutes. The group holds 100 waiting
   runs, and GitHub cancels a run over that number
   (https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency,
   read 2026-12-24 by another session of this work; not opened from this
   container). So if skipped runs take places, a stranger who posts a flood
   of comments can cancel real events: a finished CI run, or the owner's
   approval. The host has no hourly backstop by default, so such a job stands
   still until the next event for it.
3. What `GET repos/<o>/<r>/interaction-limits` answers with no limit, with a
   limit, and with a limit of the account or the organization that owns the
   repository; and the permission that the read needs. GitHub's page states
   no permission for the read
   (https://docs.github.com/en/rest/interactions/repos, read 2026-12-24 by
   another session of this work; not opened from this container). It says
   that a write gets HTTP 409 when the owning user or organization has a
   limit. So the owner may have to set the limit there.
4. That the limit "collaborators only" lets the decider GitHub App, the
   reviewer GitHub App, the GitHub App `claude` and the Copilot cloud agent
   comment. If it stops one of them, the advice to the owner is wrong for
   that install.
5. The words of the page Interaction limits, as the owner sees them.

The owner sets the limit (docs/owner-actions.md, action 20). A comment of a
stranger needs a second account.

## What it must prove

- In `factory-sandbox-public`: the run id of a comment by a stranger, whose
  job is skipped, and the run id of a comment by each account of fact 1,
  whose job runs.
- While one coordinator run goes, comments of a stranger do not make an event
  of the owner wait behind them or get lost. If they do, the fix is its own
  item (for example, the concurrency group on the job).
- The recorded answers of fact 3, and the readiness line Comment limit for
  each.
- With the limit set, one comment of each GitHub App of fact 4.
- The results in design sections 13 and 14.5, in place of "not verified".
