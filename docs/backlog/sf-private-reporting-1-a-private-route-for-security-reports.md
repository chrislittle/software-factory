# SF-PRIVATE-REPORTING-1: a person can start a private report of a security defect of the factory

**DONE 2026-12-24.** PR: docs/sf-private-reporting-1-the-private-report-is-on. Filed 2026-12-24 by SF-SHARING-FILES-1. Kind: owner setting.

> **Open board** | Closed since this list was last checked | 1 | **SF-PRIVATE-REPORTING-1** | 2026-12-24. **Private vulnerability reporting is on for the factory's repository** |

## What it is

`SECURITY.md` tells a reporter to use GitHub's private report form. GitHub
shows the form only while private vulnerability reporting is on
(https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately;
the documentation source was read 2026-12-24, and the live page was not
opened). The setting was off on 2026-12-24: GitHub's REST interface
answered `"enabled": false`.

Until it is on, `SECURITY.md` tells the reporter to open an issue with no
details. The owner can then open a draft security advisory for the details.
GitHub says: "You can create a draft security advisory to privately discuss
and fix a security vulnerability". The owner adds the reporter to it as a
collaborator
(https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/create-repository-advisory
and
https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/add-collaborators;
GitHub's documentation source, read 2026-12-24, the first page by the
independent review; the live pages were not opened). So a private place exists, but only after a public
issue and a step of the owner.

The owner switches the setting on. The build session does not change a
repository setting.

## What it must prove

- `gh api repos/<owner>/<repo>/private-vulnerability-reporting` for the
  factory's repository answers `"enabled": true`.
- The line about private vulnerability reporting in `docs/architecture.md`,
  "What is not in place yet", is gone, and action 18 is under Done.

## Done (2026-12-24)

The setting is on. The text above is the record from before.

- **Measured.** On 2026-12-24 at 19:58 UTC,
  `gh api repos/<owner>/<repo>/private-vulnerability-reporting` for the
  factory's repository answered `"enabled": true`. An earlier read on the
  same day answered `false`.
- **Not measured.** Nobody opened the report form as a reporter.
- `docs/architecture.md`: the line in "What is not in place yet" is gone.
- `docs/owner-actions.md`: action 18 is under Done. No other action was
  renumbered, because other documents name them.
- `SECURITY.md` did not change. Its sentences are true while the setting is
  on. Its other route stays for a reporter who does not see the form.
- **Tests.** No rule changed, so there is no new test and no mutation check.
  This is a change to documents only. The build ran the test files that read
  these documents, not the full suite. CI runs the full suite.
