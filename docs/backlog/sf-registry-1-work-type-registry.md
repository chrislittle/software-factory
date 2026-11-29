# SF-REGISTRY-1: the work types are entries in one registry, so adding or removing one changes nothing else

**DONE 2026-11-28.** PR: feat/sf-registry-1-work-types. Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-REGISTRY-1** | 2026-11-28. **The work types are entries in one registry, and routing chooses a builder from the entries' own data.** |

## What it is

Design section 7 and design rule 9. One registry; each entry has its key,
name, product, model, where it runs, what it can do, its CI runners, its limit
and the reason, what pays for it, on or off, and three scripts (start, status,
stop). A schema (`work-types`, hard rule 1) and a reader.

Routing (first match wins; a type that is off is skipped): a tool only the PC
has, a local suite run or a risky path goes to a PC builder that is on; size S or M
with no risky path goes to the Copilot coding agent, then the Claude cloud
builder; anything else goes to a PC builder. Only builders have a limit.

## What it must prove

- The schema and a sample with the work types of design section 7.
- One test for each routing rule, and one for each rule when its first choice
  is off.
- A type that is off gets no new job, and its running jobs are not stopped.
- A job that only a PC builder can take waits while the PC builders are off,
  and says why.
- A builder limit is never passed: with the limit reached, the next job waits.

## Done (2026-11-28)

**What was built.**

- Schema `schemas/work-types.schema.json` (v1, draft 2020-12). It has one
  entry for each choice of each role in design section 3a. Each entry has its
  key, name, roles, product, model, where it runs (`runsOn`), what it can take
  (`canDo`), its CI runners, what pays for it, on or off, `proof` (proven or
  to-prove), `ownerAcceptsUnproven`, and its start, status and stop scripts.
  A builder also has a `limit` (each-job, type or shared, always with a
  reason) and an `order` in routing. The schema refuses a limit or an order
  on an entry that is not a builder.
- Two samples. `work-types.json` is for an owner with Claude and GitHub
  Copilot: every work type of section 7 and every role of section 3a.
  `work-types.copilot-only.json` is for an owner with only GitHub Copilot.
- `ConvertFrom-SfWorkTypeRegistry`
  (`src/SoftwareFactory/Private/registry/WorkTypeRegistry.ps1`) gives back
  "ok" or "Not known" with a reason. It refuses an unknown or non-number
  `schemaVersion`. It names a missing field and its entry; it reads the
  required fields from the schema, so the two lists are the same. It refuses
  a document the schema refuses, two entries with one key, two builders with
  one routing order, and one shared limit with two sizes.
- `Select-SfWorkType` applies the routing rules of section 7 from the
  entries' data. The first builder in order that can take the job and is on
  gets it. A to-prove type is skipped unless the owner accepts it. The
  sample's orders and `canDo` lists give each section 7 rule. A builder limit
  is never passed: the job waits for its chosen type and does not go to a
  later one. Running jobs of a type that is off still count in its shared
  limit. If no type can take the job, the job waits for the owner. If only
  types that are off can take it, the job waits and the reason names them.
  An unknown job fact or running count gives "Not known".
- `Test-SfRegistryRoles` is the bootstrap's check (section 13, step 3). It
  names each missing required role (coordinator, decider, builder, reviewer,
  release security scan) and the tools that can fill it. A missing security
  reviewer or layer-2 scan does not stop the bootstrap: the check says that
  jobs which need one wait for the owner. A role filled only by a to-prove
  choice the owner accepts is complete, and the check says it is not proven.
- `Compare-SfWorkTypeRegistry` says what happens when a type is turned off or
  removed. The type gets no new job, its running jobs finish, and `Stop` is
  always false.
- `docs/design.md` section 7 (lines only in that section): the entry's roles
  and proof, the builder's `canDo` and order, the file name
  `.factory/work-types.json`, and that a job at its type's limit waits.
- `docs/schema-changes.md`: the entry `work-types v1 new`.

**Choice made.** In the sample, a choice is `proven` only when the factory
already works with it: the Claude Code builder and the reviewers on the PC,
and Claude Security. Every choice whose probe in section 10 has not run is
`to-prove`. Version 1's first choices that wait for a probe are on with
`ownerAcceptsUnproven`: the routines coordinator, the routine and Claude API
deciders, and the Copilot coding agent.

**Tests.** `tests/unit/Registry.Tests.ps1`, 80 tests:

- the reader: both samples, each refusal, and the required fields read from
  the schema;
- each routing rule, and the same rule when its first choice is off;
- the routing order against the place in the file;
- off, to-prove and owner-accepted types;
- the shared PC limit at 3 and 4, with jobs of a type that is off, above the
  limit, two groups, a type limit, and no spill to a later type;
- not known for each job fact and running count;
- reasons with names, not keys;
- a type turned off or removed;
- the role check, for each role and for both samples.

The samples also pass `tests/unit/Schemas.Tests.ps1`.

**Mutation checks: 43 applied, 43 caught.**

| Mutation | Result |
|---|---|
| M01 unknown schemaVersion read | caught |
| M02 schemaVersion that is text read | caught |
| M03 missing top-level field not named | caught |
| M04 missing entry field not named | caught |
| M05 missing builder field not named | caught |
| M06 entry with no key not named by its place | caught |
| M07 schema check skipped | caught |
| M08 two entries with one key read | caught |
| M09 two builders with one order read | caught |
| M10 shared limit with two sizes read | caught |
| M11 a type that is off is usable | caught |
| M12 the owner's acceptance ignored | caught |
| M13 to-prove read as proven | caught |
| M14 unknown size read | caught |
| M15 unknown job fact read | caught |
| M16 running count that could not be read is used | caught |
| M17 running type not in the registry ignored | caught |
| M18 PC tool need dropped | caught |
| M19 local suite need dropped | caught |
| M20 risky path need dropped | caught |
| M21 routing order ignored | caught |
| M22 no capable type does not wait for the owner | caught |
| M23 off or to-prove type not skipped | caught |
| M24 limit passed by one | caught |
| M25 jobs of an off type not counted in the shared limit | caught |
| M26 shared limit counts every group | caught |
| M27 type limit counts nothing | caught |
| M28 at the limit, the job goes to the next type | caught |
| M29 release security scan not required | caught |
| M30 security reviewer required | caught |
| M31 unproven role not said | caught |
| M32 role check always complete | caught |
| M33 role check counts choices that are off | caught |
| M34 type turned off not reported | caught |
| M35 type that was off before reported | caught |
| M36 a turned-off type stops its jobs | caught |
| M37 unread running count said as none | caught |
| M38 running count not read | caught |
| M39 removed type not reported | caught |
| S01 schema lets a non-builder have a limit | caught |
| S02 schema takes an unknown role | caught |
| S03 schema takes an unknown field | caught |
| S04 schema does not require a builder limit | caught |

**New items for what was left out.**

- SF-ROLE-CHOICE-1: the settings file (section 9) and the registry can both
  say which tool fills a role.
- SF-SUITE-LIMIT-1: nothing enforces the limit of 2 suites at once on the PC.
- SF-ROUTE-PIN-1: the owner cannot yet set the work type of one job.
- SF-REGISTRY-REMOVE-1: removing a type while its jobs run makes routing
  "Not known" for every job until they finish.
- SF-REGISTRY-PROOF-1: `proof` is typed by hand, not set by a passed probe.
- SF-WORKTYPE-SCRIPTS-1: the start, status and stop scripts named in the
  registry do not exist yet, and nothing checks them.
