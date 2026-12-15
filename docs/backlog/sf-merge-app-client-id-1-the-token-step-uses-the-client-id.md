# SF-MERGE-APP-CLIENT-ID-1: the token step of the merge workflow uses the deprecated input app-id

**OPEN.** Filed 2026-12-15 by SF-MERGE-WORKFLOW-1. Kind: code and docs.

> **Open board** | Stage 1: pieces | 105 | **SF-MERGE-APP-CLIENT-ID-1** | **The merge workflow makes its token with the input app-id, which the token action marks as deprecated** |

## What it is

The token step of `.github/workflows/factory-merge.yml` uses
`actions/create-github-app-token` v3.4.0 with the input `app-id`, from the
environment variable `FACTORY_MERGE_APP_ID`. The `action.yml` of that version
(commit `f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc`, read 2026-12-15) marks
`app-id` as deprecated: "Use 'client-id' instead." docs/owner-actions.md,
action 14, tells the owner to write down the App ID, not the Client ID.

What happens now: the step works while the action accepts `app-id`. A later
version of the action can remove the input. Then the merge job makes no
token and merges nothing.

What to build: the template uses `client-id` from a new environment
variable, and action 14 tells the owner to write down the Client ID. The
readiness check names a missing variable.

## What it must prove

- A Pester test of the template: the token step gives `client-id` and no
  `app-id`, with a mutation check.
- A sandbox run of the merge workflow makes a token with `client-id`,
  measured.
