# SF-COPILOT-AGENT-START-TOKEN-STEPS-1: the steps for the Copilot start token follow GitHub's page for fine-grained tokens

**OPEN.** Filed 2026-12-16 by SF-COPILOT-AGENT-START-BOOTSTRAP-1. Kind: docs and code.

> **Open board** | Stage 1: pieces | 68 | **SF-COPILOT-AGENT-START-TOKEN-STEPS-1** | **The click path for the Copilot start token is not checked against GitHub's page** |

## What is wrong

docs/owner-actions.md, action 17, and the Your actions line of the
bootstrap (`Get-SfCopilotStartTokenAction`) tell the owner how to make the
fine-grained personal access token that starts the Copilot cloud agent. The
permissions come from GitHub's page for an assignment to Copilot (design
section 7, read 2026-12-15). The menu and button names do not have a source:
GitHub's page "Managing your personal access tokens" was not reachable from
the build session of SF-COPILOT-AGENT-START-BOOTSTRAP-1. Action 17 says that
they are not verified (CLAUDE.md hard rule 14).

## What it must prove

- The click path, the field names (name, expiry, Repository access, Only
  select repositories, Repository permissions) and the choices for the
  expiry date match GitHub's page, cited with the date it was read.
- Whether GitHub adds Metadata: Read-only by itself is cited from the page.
- Action 17 and `Get-SfCopilotStartTokenAction` use the same words. A test
  of `CopilotStartBootstrap.Tests.ps1` holds the Your actions words.
- The "Not verified" sentence in action 17 goes, or says what is still not
  verified.
