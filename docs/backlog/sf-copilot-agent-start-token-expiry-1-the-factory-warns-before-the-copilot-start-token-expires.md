# SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1: the factory warns before the token that starts the Copilot cloud agent expires

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: design, schema and code. It takes the next target-settings version after v9 (SF-MERGE-WORKFLOW-1 takes v9).

> **Open board** | Stage 1: pieces | 25 | **SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1** | **Nothing warns the owner before the token that starts the Copilot cloud agent expires** |

## What is wrong

The owner decided on 2026-12-15 that the factory warns before the token
`FACTORY_COPILOT_START_TOKEN` expires (design section 7, How the Copilot
cloud agent starts). Nothing warns today. When the token expires, GitHub
refuses each start, and the start script answers `failed` with a reason that
names the token.

How the factory learns the date:

- Whether GitHub gives a workflow, or the app, a read of the expiry date of
  a fine-grained personal access token is not verified.
- If GitHub gives none, the owner enters the date in the settings file. That
  is a schema change of target-settings. SF-COPILOT-AGENT-START-NO-PC-1 left
  it out: another branch takes v9.

## What it must prove

- A source for the read of the expiry date, or a record that GitHub gives
  none (a documentation page with its date, or a sandbox measurement).
- If the date is in the settings file: the field, the schema version after
  v9, an entry in `docs/schema-changes.md`, a sample, and tests of the
  reader.
- The warning: the app and `Test-SfFactoryReady` show the date, and a
  warning from a fixed number of days before it. A date that cannot be read
  is Not known, never a pass.
- A test for each rule, and a mutation check for each.
