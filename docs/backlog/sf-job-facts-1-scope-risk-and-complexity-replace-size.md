# SF-JOB-FACTS-1: the size S, M or L has no definition; scope, risk and complexity replace it

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: design, schema and code.

> **Open board** | Stage 1: pieces | 17 | **SF-JOB-FACTS-1** | **Routing uses a size S, M or L that nothing defines; scope, risk and complexity with written rules replace it** |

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
