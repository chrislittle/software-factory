# SF-SETTINGS-1: each target has one settings file that says what is special to it

**DONE 2026-11-28.** PR: feat/sf-settings-1-target-settings.

> **Open board** | Closed since this list was last checked | 1 | **SF-SETTINGS-1** | 2026-11-28. **Each target now has one settings file with a schema, a reader that refuses what it cannot read, and a risky-path check that answers from the file.** |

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

## Done (2026-11-28)

**Built.**

- `schemas/target-settings.schema.json` (draft 2020-12, `schemaVersion` const
  1): the risky paths (`risk.securityPassPaths`, `risk.layer2ScanPaths`, as
  path patterns); the version limits; the paid tests; the CI runners; the
  release steps (the release workflow, the public repository, the later steps
  with who starts each); the builder share for later versions; whether the
  factory merges by itself; who makes the merge call; the spend limits; the
  trusted sources; the coordinator's lock issue and its Azure region. No
  other field is allowed, at any level. One rule across fields is in the
  schema too: a later step in the public repository needs the public
  repository. (After the review: no `roles`; see "Review: FIX FIRST".)
- Three samples: `target-settings.json` (the sandbox, with the four later
  steps of the two-repository example in design section 9),
  `target-settings.minimal.json` (the required fields only) and
  `target-settings.azure-functions.json` (the Azure Functions app makes the
  merge call; no lock issue). Owners and logins are `contoso` (hard rule 11).
- `Read-SfTargetSettings` (Public): takes the JSON text, so it is pure; the
  read from the target is SF-SETTINGS-3. It refuses, in one error that starts
  "The settings file is refused.", with one plain sentence for each reason:
  an empty text, text that is not JSON, JSON that is not an object; no
  `schemaVersion` or any version but 1 (then it names nothing else, so it
  never guesses at the fields of a version it does not know); each missing or
  null required field, named in words and by path; each field it does not
  know (names compared with their case, as the schema does); each value of
  the wrong kind; each path pattern that cannot match a path; a later step in
  the public repository with no public repository; and two paid tests with
  one name (case ignored). It gives back an object of type `SoftwareFactory.TargetSettings` with
  the defaults filled in.
- `Get-SfTargetSettingsField` (Private): the field table the reader walks.
  The tests compare it with the schema field by field, both ways (names,
  required, kind, default, minimum, pattern, enum values, null), so the two
  cannot drift.
- `Test-SfRiskyPath` (Public): true when any of the paths matches a pattern
  in the settings that came from the reader. A path that needs the layer-2
  scan needs the security pass too; `-Layer2Scan` asks only the layer-2 list.
  Case is ignored and a backslash is read as /, because a false "risky" costs
  one review and a false "not risky" skips the security pass. No path, or an
  empty path, is refused.
- `docs/design.md` section 9 (only that section): the file is
  `.factory/settings.json`, the full list of what it holds, and which
  settings have a default.
- `docs/schema-changes.md`: the `target-settings v1 new` entry.

**The defaults, and one difference from the text above.** "What it is" asked
for a default for every design rule 10 setting. The design names a default
only for the version limits (section 8), the builder share of 1 (section 4b),
one repository with no later steps (section 9), and the merge call "not
decided" (section 5). These have defaults in the schema and the reader. The
CI runners, the paid tests, the release workflow, the spend limits, whether
the factory merges by itself, the risky paths and the trusted sources are
required: a guess would be wrong for some target. The lock issue and the
Azure region have no default; `Get-SfCoordinatorSettingsProblem` says when
the registry's coordinator needs one. Design section 9 now says this, and says that for these the
default of design rule 10 comes from the bootstrap (SF-SETTINGS-4).

**The lock issue.** The coordinator's lock is made of claim comments on one
lock issue for each target, and design section 5 says its number is in the
settings file. The routine probes measured it (SF-ROUTINE-PROBES-1, merged
into this branch from main). This branch does not measure it.

**Tests.** `tests/unit/Settings.Tests.ps1`, 146 tests: the samples read; the
field table and the schema agree, and the comparison finds a planted
difference; each of the 22 required fields left out is refused by name, and
the schema refuses the same file; schema versions 2, 0, "1", 1.5 and none;
six kinds of text that are not a settings object; five unknown fields and a
field in another case; 26 values of the wrong kind, each refused by the
reader and by the schema; the rules across fields; each of the 17 defaults
filled in, and each one changed and read back (the table of changes is
proven to cover every default of the schema); and 26 path pattern cases, a
change to the file that changes the answer, layer-2 paths, a list of paths,
settings that did not come from the reader, and no path.

**Mutation checks: 64 applied, 63 caught, 1 equivalent.** Each ran in its
own copy of the worktree, so the worktree was never changed.

| # | Mutation | Result |
|---|---|---|
| 1-3 | Reader: an unknown version read; no version read; the text "1" read as version 1 | caught (5, 1, 1 failed) |
| 4-6 | Reader: no empty-file check; text that is not JSON not refused; JSON that is not an object not refused | caught (2, 1, 3) |
| 7-10 | Rules: Azure Functions with no region; a public later step with no public repository; a null public repository counted as given; two paid tests with one name | caught (1, 2, 1, 1) |
| 11-12 | Reader: refusals not thrown; no type name on the result | caught (60, 31) |
| 13-18 | Object: unknown field not refused; unknown check ignores case; presence check ignores case; missing required field not refused; default not filled; optional object not filled | caught (6, 1, 1, 25, 3, 3) |
| 19-20 | Value: null read where not allowed; null refused where allowed | caught (2, 20) |
| 21-25 | Value: no whole-number check; no whole-number minimum; a fraction read as whole; no number check; no number minimum | caught (5, 3, 1, 1, 1) |
| 26-30 | Value: no true-or-false check; empty text read; no text pattern check; enum ignores case; no enum check | caught (2, 1, 2, 1, 2) |
| 31-35 | Value: texts list with no minimum; empty text in it; one text as a list; no path pattern check; one text as a pattern list | caught (1, 1, 1, 3, 1) |
| 36 | Value: an empty path pattern read | equivalent: the pattern rule already refuses an empty text, so the extra check was removed |
| 37-39 | Value: no object check; no list-of-objects check; no check of each object in a list | caught (1, 1, 1) |
| 40-45 | Field table: a version limit default changed; the builder share default changed; the coordinator default changed; the lock issue not required; the path pattern rule takes anything; the patch Must default changed | caught (4, 2, 53, 2, 3, 4) |
| 46-51 | Path pattern: **/ needs a folder; * crosses folders; ? is any character; no escape; no start anchor; no end anchor | caught (2, 1, 1, 3, 2, 2). The end anchor survived first; two cases were added (`release.yml.bak`, `src/a.ps1x`) |
| 52-60 | Risky path: layer-2 path not risky; -Layer2Scan ignored; case compared; backslash kept; ./ kept; leading / kept; any object taken as settings; only the first path read; no path answered "not risky" | caught (1, 1, 2, 1, 1, 1, 1, 1, 3) |
| 61-63 | Schema: lock issue minimum 0; other fields allowed at the top; no Azure region rule | caught (2, 2, 1) |
| 64 | Schema: ciRunners not required | caught (3) |

**New items for what is left.**

- SF-SETTINGS-2: nothing says what an area is, so "Must items in one area"
  cannot be counted.
- SF-SETTINGS-3: nothing reads `.factory/settings.json` from the target yet,
  and a refused file does not yet stop that target's jobs.
- SF-SETTINGS-4: the bootstrap has no source yet for the settings with no
  default (the lock issue, the spend limits, whether the factory merges by
  itself, and the rest).

**Review: FIX FIRST.** The independent review found two must-fix findings
and notes. The coordinating session added two decisions: `Test-SfRiskyPath`
is the one risky-path classifier for the whole factory (the guard calls it
after this merges), and the work-type registry alone holds the role choices.

1. MUST FIX: path patterns that can never match (`./infra/**`, `infra/`,
   `infra/** `) were read, so a risky folder written that way was never
   risky. Fixed by refusing: the schema (`$defs.globs`) and the field table
   hold one strict rule (no `./` or `/` at the start, no `/` at the end, no
   space at either end, no backslash, no empty folder name, no `.` or `..`
   folder, `**` only as a whole folder name). The reader names each pattern
   that cannot match and says once how to write one ("For a folder, write
   infra/**"). Tests: 16 patterns refused by the reader and the schema, 8
   accepted. `a**/b` is refused (the note's choice).
2. MUST FIX: no trusted sources and no merge-call setting. Added
   `trustedSources` (each entry: `kind`, `login`, `performedViaGitHubApp`;
   required, no default) and `mergeCall` (`not-decided` by default,
   `coordinator-routine`, `azure-functions`, `owner-command`). The lock issue
   is no longer required by the reader. It is needed only when the
   coordinator is the routine.
3. Decision: `roles` and its six defaults were removed; design section 9
   says the registry holds the role choices, and the release security scan
   in the section 9 table is the registry's choice. The reader no longer
   knows the coordinator, so the new public `Get-SfCoordinatorSettingsProblem`
   takes the registry's coordinator choice. It says when the routine has no
   lock issue, or when the Azure Functions app has no Azure region. The
   Azure Functions app needs the region as coordinator or when it makes the
   merge call. Design rule 9, rule 10 and section 3a still name the settings
   file for role choices. SF-SETTINGS-5 holds that, and points at
   SF-ROLE-CHOICE-1 on the registry branch, which is not on `main` yet.
4. NOTE: duplicate paid-test names in another case: test added (the
   case-insensitive rule now has a catching test).
5. NOTE: `**` inside a name: refused (finding 1).

**Fix round tests.** `tests/unit/Settings.Tests.ps1`, 176 tests now: 24
required fields, 12 defaults, the path pattern rule (16 refused, 8 read),
the coordinator settings for each registry choice (7 tests), and the
trusted sources and merge call values.

**Fix round mutation checks: 24 applied, 24 caught.** The path pattern
mutations change the field table and the schema the same way, so the test
that compares the two cannot be what catches them.

| # | Mutation | Result |
|---|---|---|
| F1-F6 | Pattern rule: `.` and `..` allowed; a space at the start; a space at the end; `**` inside a name; a backslash; an empty folder name | caught (5, 1, 1, 3, 1, 5). The space at the end and the backslash survived first: the planted patterns also held a `**` inside a name. Two patterns were added that break one rule only (`infra/main.bicep `, `src\guard\main.ps1`). |
| F7-F10 | Reader: a number read as a pattern; the way to write a pattern not said; a bad pattern not counted; a bad pattern not named | caught (1, 15, 15, 15) |
| F11 | Paid test names compared with their case | caught (1) |
| F12-F17 | Field table and schema: mergeCall default changed; trustedSources not required; any login; any GitHub App name; GitHub App may not be null; any kind | caught (2, 2, 1, 1, 49, 1) |
| F18-F24 | `Get-SfCoordinatorSettingsProblem`: the routine needs no lock issue; Azure Functions needs no region; the merge call by Azure Functions needs no region; Azure Functions needs the lock issue too; any coordinator name taken; any settings object taken; the optional coordinator object not filled | caught (3, 1, 2, 2, 1, 1, 3) |

First-round mutations of code that the fix round removed (the role
defaults, the Azure region rule in the reader and the schema, the old path
pattern check) no longer apply; every other first-round mutation targets
code that did not change.

**New item from the fix round.** SF-SETTINGS-5: the role choices are in the
registry; three design lines still name the settings file, and nothing yet
passes the registry's coordinator choice to `Get-SfCoordinatorSettingsProblem`.

**Re-review: FIX FIRST.** Two findings, both handled.

1. A pattern with no wildcard (`.github`, `infra`) was read and matched
   nothing under that folder, while design section 9 says a pattern names a
   file or a folder. Fixed: a pattern with no `*` and no `?` matches the path
   and every path under it, as if `/**` were added; `infra` does not match
   `infrastructure/a`, and `docs/*.md` (a wildcard) does not become a
   folder. A control character (a tab, a line break) inside a name is now
   refused by the schema and the field table. Tests: 6 path cases, 2
   refused patterns.
2. The guard side and the coordinator names are recorded in SF-SETTINGS-5.
   The guard's next fix round aligns to this file's trusted-source shape and
   calls `Test-SfRiskyPath`. `Get-SfCoordinatorSettingsProblem` now takes the
   registry's names (`routines-coordinator`, `azure-functions-coordinator`)
   with their case, and refuses the old names.

**Re-review mutation checks: 5 applied, 5 caught.**

| # | Mutation | Result |
|---|---|---|
| R1 | A pattern with no wildcard is not a folder | caught (3 failed) |
| R2 | Every pattern is a folder, wildcards too | caught (1) |
| R3 | Control characters allowed (field table and schema together) | caught (2) |
| R4 | The coordinator names compared without case | caught (1) |
| R5 | The old coordinator name `claude-routines` taken | caught (1) |

Tests now: 184 in `tests/unit/Settings.Tests.ps1`.