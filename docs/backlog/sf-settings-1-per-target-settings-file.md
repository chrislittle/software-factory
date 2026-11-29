# SF-SETTINGS-1: each target has one settings file that says what is special to it

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 12 | **SF-SETTINGS-1** | **The factory has no place yet for what is special to a target repository** |

## What it is

Design section 9, last paragraph: "The per-target settings file holds what is
special to a target: its risky paths, when the security pass and the layer-2
scan are needed, the version limits, the release workflows and the public
repository." Also the later-version builder share (section 4b), whether the
factory merges by itself (section 12), and the spend limits (CLAUDE.md hard
rule 7).

Design rule 10 adds these settings, each with a default:

- the target's CI runners, by name, which the work types use (section 7);
- what a paid test is, for the version limits (section 8);
- which release steps apply, and the target's release workflows in order
  (section 9);
- which tool fills each role (section 3a), with the release security scan
  (Claude Security or the target's own code scanning);
- the Azure region of the Azure Functions coordinator, when it is used
  (section 5).

A schema (`target-settings`, hard rule 1), a sample for `factory-sandbox`, and
a reader that refuses a file it cannot read by name (an unknown
`schemaVersion`, a missing field) - never a guess.

## What it must prove

- The schema and a sample for the sandbox; a contract test reads the sample.
- The reader refuses an unknown `schemaVersion` and each missing required
  field, with a reason in plain words.
- "Is this path risky" is answered from the file, and a test changes the file
  and sees the answer change.
- Each design rule 10 setting above has its default in the schema, and a test
  reads a file with each one changed and sees the change.
- No real identifier in the sample (hard rule 11).
