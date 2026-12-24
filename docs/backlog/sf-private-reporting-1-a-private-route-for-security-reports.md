# SF-PRIVATE-REPORTING-1: a person can start a private report of a security defect of the factory

**OPEN.** Filed 2026-12-24 by SF-SHARING-FILES-1. Kind: owner setting. Waits for the owner (docs/owner-actions.md, action 18).

> **Open board** | Waiting on the owner | 18 | **SF-PRIVATE-REPORTING-1** | **Private vulnerability reporting is off, so a reporter cannot start a private report of a security defect** |

## What it is

`SECURITY.md` tells a reporter to use GitHub's private report form. GitHub
shows the form only while private vulnerability reporting is on
(https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately,
read 2026-12-24). The setting was off on 2026-12-24: GitHub's REST interface
answered `"enabled": false`.

Until it is on, `SECURITY.md` tells the reporter to open an issue with no
details. The owner can then open a draft security advisory, which is private,
and add the reporter to it as a collaborator
(https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/create-repository-advisory
and
https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/add-collaborators,
both read 2026-12-24). So a private place exists, but only after a public
issue and a step of the owner.

The owner switches the setting on. The build session does not change a
repository setting.

## What it must prove

- `gh api repos/<owner>/<repo>/private-vulnerability-reporting` for the
  factory's repository answers `"enabled": true`.
- The line about private vulnerability reporting in `docs/architecture.md`,
  "What is not in place yet", is gone, and action 18 is under Done.
