# SF-GALLERY-PUBLISH-1: a release workflow publishes the module to the PowerShell Gallery

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: CI. Waits for the owner's PowerShell Gallery account.

> **Open board** | Waiting on the owner | 12 | **SF-GALLERY-PUBLISH-1** | **The module is not on the PowerShell Gallery, so the one install method does not work yet** |

## What it is

Design section 14.6. The one install method is
`Install-PSResource SoftwareFactory`. A release workflow in the factory
publishes the module at each release tag (SF-FACTORY-RELEASES-1).

- The owner makes a PowerShell Gallery account and an API key, and keeps the
  key in a GitHub secret (docs/owner-actions.md). The build session never
  holds the key.
- The workflow reads the key only from that secret, in a job that runs only
  on a tag, with `permissions: contents: read`.
- Whether the name `SoftwareFactory` is free on the PowerShell Gallery is
  not verified; this item reads it first.

## What it must prove

- `Install-PSResource SoftwareFactory` on a PC installs the version of the
  newest tag.
- The workflow runs only on a tag: a CI gate test reads its trigger.
- The security pass reads the workflow (AGENTS.md section 5: anything under
  `.github/`).
