# SF-RISKY-GLOB-1: a risky-path pattern with `!` or `{a,b}` is read as plain text, so it protects nothing

**DONE 2026-12-24.** PR: fix/sf-risky-glob-1-refuse-unread-patterns. Filed 2026-11-30 by SF-ROUTE-1 (second re-review). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RISKY-GLOB-1** | 2026-12-24. **The settings file refuses a path pattern with an exclamation mark, a brace or a comma, and says how to write it.** |

## What is wrong

The settings reader (`Read-SfTargetSettings`) accepts risky-path patterns such
as `!infra/**` and `src/{a,b}/k.ps1`. The glob (`ConvertFrom-SfPathGlob`)
reads `!`, `{`, `}` and `,` as plain characters. So:

- `src/{a,b}/k.ps1` matches no real path; `src/a/k.ps1` is not risky.
- `!infra/**` matches no real path; it neither adds nor removes a path.

The guard and routing agree with each other, so neither is weaker than the
other. But an owner who writes a negation or a brace list in the settings
file gets no protection for those paths, and nothing tells the owner.

## What it must prove

- A design decision first (design section 7): refuse these characters in a
  risky-path pattern, or support brace lists. The safe choice is to refuse.
- A test: the settings reader refuses a pattern with `!`, `{`, `}` or `,`,
  with an owner sentence that names the pattern.
- A test: the sample settings still load.
- A mutation of each refused character.

## Done (2026-12-24)

The owner decided to refuse these patterns, not to support lists in braces.
Design section 7 (When a Paths entry is risky) holds the decision, and
section 9 holds the rule.

**What changed.** Settings schema version 10. The reader and the schema
refuse a path pattern that holds `!`, `{`, `}` or a comma. The reader names
each pattern: 'The path pattern "src/{a,b}/k.ps1" in the paths that need the
security pass (risk.securityPassPaths[0]) holds a character that a path
pattern cannot hold.' Then it says once for the list how to write it: one
path pattern for each path, and `?` in the place of the character when a real
path holds it. A pattern for a folder must then end with `/**` (the fix round
below). A pattern that also cannot match a path gets both sentences. A
file of version 2 to 9 with such a pattern is refused too. The list of the
characters is in one place, `$globRefused` in `Get-SfTargetSettingsField`:
the rule and the sentence use it.

**What each sibling place does now.**

- The four lists (`risk.securityPassPaths`, `risk.layer2ScanPaths`,
  `testRecord.notNeededPaths`, `testRecord.testPaths`) share one pattern in
  the reader and one in the schema, so all four refuse. In `notNeededPaths`
  the defect was worse than no effect: `docs/**` with `!docs/api/**` gave
  `docs/api` no test record, and the owner had asked for one.
- The floor (`Get-SfRiskyPathFloor`): no pattern holds one of the characters.
  A test holds each floor pattern to the rule.
- Routing (`JobRouting.ps1`): it reads the patterns from settings that the
  reader accepted, so no change. A Paths entry of an item file with one of
  the characters was Not known already.
- The guard, the merge proof and the branch risk step read the settings
  through the reader. Such a file is Not known, and the guard refuses the
  merge. A new guard case proves it.
- `MergeCommandPlan.ps1` and the test record code (`TestRecord.ps1`,
  `Test-SfTestRecordNeeded.ps1`) take settings from the reader only. No
  change.
- The bootstrap: it writes two patterns, and neither holds one of the
  characters. It writes version 10. The move of version 9 to version 10
  changes the version only, and never rewrites a pattern. The bootstrap stops
  with the reader's sentence when the target's file holds such a pattern.
- The app: it writes no settings. It shows Not known with the reader's
  sentence for such a file. `complexPlaceDefault` knows version 10. The demo
  data is version 10.
- The samples: none held such a pattern. The settings inside the two merge
  proof samples still read.
- The documents: design sections 7 and 9 and `docs/architecture.md` say the
  rule. `docs/architecture.md` states no version number now
  (SF-ARCH-SCHEMA-TABLE-1). `docs/owner-actions.md` and the bootstrap's sentence about
  `merge-workflow` name version 10. `docs/agent-guide.md`,
  `docs/user-guide.md` and `README.md` do not say how to write a pattern.

**Tests.** New `tests/unit/SettingsVersion10.Tests.ps1` (50): six patterns in
each of the four lists, through the reader and the schema; the same answer of
both for each printable character; versions 2 to 9; both sentences; the hint
with `?`; the floor; the samples; the move; the app's reason. One new case in
`tests/unit/Guard.Tests.ps1`. The tests of the newest version number moved to
10 on purpose. So did one value in the attack list of the guard
(`tests/fixtures/guard-attacks/attacks.json`, `settings-future-version`): its
version that the reader does not know was 10, and is 11 now. What the case
expects did not change. The floor test in `tests/unit/Settings.Tests.ps1` with
`!CLAUDE.md` changed on purpose: the reader took that pattern before, and
refuses it now.

**Mutation checks: 24 applied, 24 caught.** Each of `!`, `{`, `}` and the
comma left out of the field table (4) and of the schema (4). In the reader:
no sentence for a character; the characters not taken out before the second
check; no second check; no hint for a character; the other hint for each
refusal; older versions not refused; the result says 9; version 10 not known.
`testRecord.testPaths` with a pattern that takes any text. The move writes 9;
the move takes any version; the last move left out. The bootstrap writes 9.
No default places for version 10 in the module, and in the app. The attack
list's unknown version back at 10. The no-merge gate refused the first form
of the refusal code (a method call), so the code uses operators; the five
reader mutations of that code ran again on the last form.

**Filed.** SF-RISKY-GLOB-2: square brackets, round brackets and `|` have the
same defect, and a real path can hold them, so the owner decides.

### Fix round (2026-12-24)

The review of commit 60dae70 said FIX FIRST.

- **MUST FIX: the advice of the refusal could remove the protection of a
  folder.** A pattern with no `*` and no `?` covers every path under it, and
  a pattern with a `?` does not. So `infra,old` protected
  `infra,old/main.bicep`, the refusal said to write `?`, and `infra?old` did
  not protect it. The refusal now says that a pattern for a file ends with
  the file name, and that a pattern for a folder must end with `/**`. Design
  section 9, `docs/schema-changes.md` and SF-RISKY-GLOB-2 say the same. A
  test takes the refusal for six forms that worked before, writes each one
  again as the refusal says, and proves that each path stays protected.
- **"Protects nothing" was not true for a plain name.** `infra,old` did
  protect a real folder of that name. Corrected in design sections 7 and 9,
  `docs/schema-changes.md`, SF-RISKY-GLOB-2 and the code comments.
- **The bootstrap had no test with such a file.** New: a version 9 and a
  version 10 file with `infra,old`. The bootstrap stops, names the pattern
  and writes no settings file.
- **The guard case held three of the characters together.** It holds a comma
  alone now.
- **An old version number** in SF-SETTINGS-FREEZE-1: corrected.
- **The help of the move to version 10** said "he" for the owner: "they" now.
- **The review-traps skill** has the new kind of trap.

One limit stays: `infra?old/**` covers the paths under the folder, not the
path `infra,old` itself. That path is in a pull request only when it is not
a folder, for example a submodule or a file.

**Tests.** `SettingsVersion10.Tests.ps1` has 57 tests now, and
`Bootstrap.Tests.ps1` has two more. **Mutation checks of this round: 8
applied, 8 caught.** The folder sentence, the file sentence and the `?`
sentence taken out of the refusal, one at a time; the comma accepted (the
guard case, and the bootstrap test); older versions not refused; no stop
reason of the bootstrap; a stop reason that does not name the pattern.

**Filed.** SF-DESIGN-SETTINGS-VERSIONS-1: the design says that the settings
reader and its moves stop at version 4. SF-PATTERN-UNICODE-SPACE-1: the
reader and the schema disagree on a Unicode space at an end of a pattern.

### After main was merged in (2026-12-24)

SF-JSON-LIST-READ-1 came to main while this branch was open.

- Its tests of the settings file expected version 9 as the newest. They cover
  version 10 now.
- `ConvertTo-SfSettingsVersion10` took a list with one settings file in it as
  that file. Its only caller refuses the list first. The move refuses the list
  itself now, with a test. The test failed before the fix. The older moves are
  in SF-JSON-LIST-READ-2.
