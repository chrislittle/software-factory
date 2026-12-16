# SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1: the factory warns before the token that starts the Copilot cloud agent expires

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: design, schema and code. It takes the next target-settings version after v9 (SF-MERGE-WORKFLOW-1 takes v9).

> **Open board** | Stage 1: pieces | 58 | **SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1** | **Nothing warns the owner before the token that starts the Copilot cloud agent expires** |

## What is wrong

The owner decided on 2026-12-15 that the factory warns before the token
`FACTORY_COPILOT_START_TOKEN` expires (design section 7, How the Copilot
cloud agent starts). Nothing warns today.

What happens today when the token expires, or the secret is not set (review
round 1 of SF-COPILOT-AGENT-START-NO-PC-1 fixed it to this):

- GitHub answers HTTP 401 to the first call of the run: the read of the
  settings file. The run starts nothing, posts nothing, and writes no end
  record, so the job's start stays Not known until the time limit of the
  work type.
- The step ends with exit code 1, so the owner sees a failed run in GitHub
  Actions. Its log says that GitHub answered HTTP 401, and that the token
  in the secret `FACTORY_COPILOT_START_TOKEN` can be expired or missing.
- With no secret at all, `GH_TOKEN` is empty, and the run makes no call. It
  is red, and its log names the secret.
- A 401 at the call that assigns the job ticket (a token that expired in the
  run) gives `failed`, the end record with `failed`, a red run, and the same
  line in the log.

So the owner learns only after a start fails, from a red run. Nothing warns
before.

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
