# SF-GUARD-FIELD-KEYS-1: a field with the name Keys hides unknown fields from the guard and the settings reader

**OPEN.** Filed 2026-12-24 by SF-GUARD-ATTACK-TESTS-RAW-1. Kind: code, security.

> **Open board** | Stage 1: pieces | 31 | **SF-GUARD-FIELD-KEYS-1** | **A field with the name Keys turns off the refusal of an unknown field, and can turn off a check in the settings file** |

## What it is

`ConvertFrom-Json -AsHashtable` gives a dictionary. In PowerShell,
`$table.Keys` gives the value of an entry with the name `Keys` when the
dictionary has one, and not the list of names. Four readers find the unknown
fields of a document with `.Keys`.

Measured 2026-12-24 (PowerShell 7.5.4):

- **The guard** (`Get-SfGuardDecision`, `$Proof.Keys`). A proof with
  `"override": true` is refused. The same proof with
  `"Keys": ["schemaVersion"]` too got `allow`. A proof with `"Keys": []` and
  no other unknown field got `allow` too.
- **The settings reader** (`Read-SfTargetSettings`, `$doc.Keys`). A settings
  file has `"gamingCheck": true` and a `testRecord` section. With a field
  `Keys` that lists every other field name, the reader gave the gaming check
  off and the test record check off, and refused nothing. A merge proof
  with that file and the answer "games the checks" got `allow`.

- **The reader of an inner object of the settings file**
  (`Read-SfSettingsObject`, `$Node.Keys`). An unknown field in `release` is
  refused by name. With `"Keys": ["workflow"]` beside it, the file is read.
- **The app action reader** (`ConvertFrom-SfAppActionRequest`, `$doc.Keys`).
  A request with an unknown field is refused. With
  `"Keys": ["action", "schemaVersion"]` beside it, the request is read as
  the action pause.

**What it can do today.** The factory writes the proof itself, and it writes
no field `Keys`. The guard acts on no unknown field, so in the proof the gap
hides a wrong writer and opens nothing by itself. The settings file is text
that a pull request can change. There the file shows a check as on, and the
factory reads it as off.

## What it must prove

- `Test-SfMergeAllowed` refuses a proof with a field `Keys`, and a proof
  with `Keys` and `override`, with the check `proof`. Each is a case in
  `tests/fixtures/guard-attacks/attacks.json`.
- `Read-SfTargetSettings` refuses a file with a field `Keys`, at the top and
  in an inner object, and names the field.
- `ConvertFrom-SfAppActionRequest` refuses a request with a field `Keys`.
- Every other reader in `src/SoftwareFactory` that takes `.Keys` or `.Count`
  of a parsed document is checked, and the item says the result for each.
- Mutation checks: each changed read is put back, and a test fails.
- A change to a refusal of the guard needs the owner's branch scan (AGENTS.md
  section 5).
