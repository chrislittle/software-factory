# SF-JOB-FACTS-1: the size S, M or L has no definition; scope, risk and complexity replace it

**DONE 2026-12-05.** PR: feat/sf-job-facts-1. Filed 2026-11-30 from the app review of what the owner can set. Kind: design, schema and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-JOB-FACTS-1** | 2026-12-05. **Routing reads scope, risk and complexity, not a size. The settings file holds the complexity definitions and where each may run.** |

## What is wrong

Routing reads a `size:S`, `size:M` or `size:L` label (design section 7,
How the coordinator routes a job). Nothing defines what each size means:
design section 4a says only "S or M; a child of size L is split again", and
the work-type schema, the app's Routing rules screen and the user guide give
no meaning. Nothing writes the label either (SF-ROUTE-INPUTS-1). So the owner
has no rule to choose a size, and every new job waits at routing.

A size is also the wrong fact. Routing asks one question: can this job go to
a cloud builder in one go, or does it need a stronger worker? That depends on
facts that each have a name.

## The decision (owner, 2026-11-30)

The size label goes. Three named facts replace it, each with a written rule
in the settings file that the owner can read and change, and a default:

| Fact | Answers | Who decides | What it changes |
|---|---|---|---|
| Scope | one job / a feature that needs a design | the decider, from the written rule (design section 4a already has this answer) | a feature gets a design and a split first |
| Risk | normal / risky | rules first (the floor of risky paths and the settings file); the decider can raise it to risky, never lower it | a risky job gets the security pass and never goes to a cloud builder |
| Complexity | routine / complex | the decider, from the written definitions | which work type, model and effort the job gets (SF-MODEL-CHOICE-1) |

A decider that is not sure answers "not sure", and the job waits for the
owner (hard rule 13).

## What it must prove

- The design first: sections 4, 4a, 6 and 7 use scope, risk and complexity,
  and no part uses the size label. The label names, their one writer, and
  the settings fields with their defaults.
- The schema change: the settings file holds the definitions of complexity
  (with a default) and the routing map from complexity to work type; the
  work-type registry's `canDo` loses `size-S`, `size-M` and `size-L`. Both
  bump `schemaVersion`, with samples and a docs/schema-changes.md entry.
- Pester cases for routing with each combination, and a missing or doubled
  label as Not known. A mutation for each rule.
- The app's Routing rules screen shows each definition from the settings
  file, and node tests drive it with real-shaped data.
- SF-ROUTE-INPUTS-1 is changed to write these labels, not the size.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design sections 6 and 7 now use the three job facts of this item before it
is built. This item still names the labels, their one writer and the
settings fields. Two things build on it:

- The difficulty of a job, Easy or Hard, is a rule from the three facts. It
  is not a fourth fact, and it has no label (SF-DIFFICULTY-1).
- The path rules read the difficulty to choose the Claude path or the
  GitHub Copilot path (SF-ROUTE-PATHS-1). The routing map of this item, from
  complexity to work type, must fit rule 2 of those rules: write both as one
  setting, not two.

Found by SF-QUEUE-AGENT-1: the answer word `routine` for the complexity is
also the old name of a Claude product. The product names gate
(`tests/unit/ProductNames.Tests.ps1`) refuses it in the design and in the
app outside a code span. The design writes the two answer words in code
spans for now. This item chooses the word that the owner reads on screen,
for example "simple", and asks the owner, because the owner decided the
words on 2026-11-30.

## The decision (owner, 2026-12-05)

The two complexity answers that the owner reads are "Simple" and "Complex".
"Simple" replaces the word routine, which is also the old name of a Claude
product. The label values are `complexity:simple` and `complexity:complex`.

## Done (2026-12-05)

**What changed.**

- The design first (sections 4, 4a, 6, 7 and 9). Section 4 has a block "The
  job facts": the labels `scope:one-job` or `scope:feature`,
  `complexity:simple` or `complexity:complex`, and `risk:risky`. The one
  writer is the coordinator, at intake (SF-ROUTE-INPUTS-1). The decider
  writes only its answers. Risk: the rules first, and the decider can only
  raise it, so no label says normal and any `risk:` label is risky.
- Routing (`JobRouting.ps1`, `Select-SfWorkType.ps1`) reads the three facts.
  A feature goes to no builder: the job waits for the owner, and no other
  fact is read. No scope or complexity label, two of one kind, or a value
  outside the fixed words is Not known. A scope or complexity label name
  compares with no case, its value with its case.
- One setting, `complexity`, in the settings file (`target-settings` v5):
  for simple and complex, a `definition` and `runsOn`, the places where a
  builder of it may run. Defaults: a simple job anywhere, a complex job on
  the PC. Routing takes only a builder whose `runsOn` is in those places.
  The path rule 2 of SF-ROUTE-PATHS-1 goes into the same setting (design
  section 7), so it is one setting, not two. The bootstrap writes version 5,
  and `ConvertTo-SfSettingsVersion5` moves a version 4 file.
- The registry (`work-types` v3): `canDo` lost `size-S`, `size-M` and
  `size-L`. The reader reads a version 1 or 2 file with the sizes taken out.
  The samples, the catalogue and the demo snapshot are version 3.
- The bootstrap makes the five job fact labels in place of the three size
  labels.
- The app: the Routing rules screen shows each complexity, its definition
  and its places, says "Not set. The default applies." for a default, and
  "Not known" for a value it cannot read. It says a feature waits for the
  owner. A size of an older registry is not shown.
- The docs: `docs/schema-changes.md` (two entries), the user guide, the
  architecture page, and the backlog README template. The items
  SF-ROUTE-INPUTS-1, SF-ROUTE-PATHS-1, SF-DIFFICULTY-1, SF-SCHEMA-MOVES-1
  and SF-ROUTE-RISK-LABEL-1 are changed to the new labels and setting.

**Tests.** Route.Tests.ps1 (a case for each missing, doubled or wrong-case
label; the feature; each complexity with the default places and with
places of the settings; `risk:risky` and a hand-written `risk:normal`; the
reasons that name the places; no settings). Registry.Tests.ps1 (the
reader moves version 1 and 2, refuses a size in version 3, reads an empty
`canDo`; routing with the job facts). Settings.Tests.ps1 (version 5, the
defaults, each refusal of `complexity`, an older file with `complexity`).
InstallNovice.Tests.ps1 and Bootstrap.Tests.ps1 (the move to version 5, the
labels). Coordinator.Tests.ps1 (a complex job, a simple job, a feature, no
complexity label, at the coordinator run). A new node test file,
`tests/js/app-job-facts.test.js` (8 tests): the page's defaults equal the
schema's defaults, values that disagree with the defaults, a version 4
file, values the app cannot read, a failed read, the screen escaped, and
no size word.

**Mutation checks.** 37 applied, 37 caught: 11 in routing's label reads,
9 in `Select-SfWorkType`, 2 in the registry reader, 5 in the settings
reader and its fields, 2 in the bootstrap, 1 in the work-types schema and
7 in the app.

**Filed.** SF-RISK-LABEL-CASE-1: a `risk:` label in capitals is not read
by routing, the step table or the app.
**Found on the way.** The guard's test of a settings version that the
reader refuses used version 5, which is now read. It uses version 6. The
new helper of the place words has a singular name, for the analyzer.

**Full suite.** `./tools/Invoke-SfTests.ps1` on 2026-12-05, with main
merged in: the analyzer clean, 3954 Pester tests passed, 0 failed, and 9
node test files passed.
