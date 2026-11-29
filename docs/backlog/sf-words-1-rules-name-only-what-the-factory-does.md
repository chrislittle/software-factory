# SF-WORDS-1: the factory names no target and only what it does, and goes into any repository

**DONE 2026-11-29.** PR: chore/schema-changes-wording.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORDS-1** | 2026-11-29. **The factory names no target and only what it does; the design says it goes into any repository with any tools.** |

## What it is

The rules were first copied from the first target's repository. Some of the
target's product words came along: the file for schema changes had a name
from the target's own work, and the scaffold item listed the target's product
as "left out". The owner read them and asked why the factory talks about work
it does not do. No review had found them, because no rule asked a reviewer to
look.

The owner then set the rule for all of it: the factory will be used on many
projects, so it must work whatever tools its owner has, and it must go into a
new or an existing repository by itself.

## Done (2026-11-29)

- The schema change log is now `docs/schema-changes.md`, and every rule,
  skill and generated Copilot file points at it. The third paragraph of an
  entry is `**Old documents.**`.
- The scaffold item's "left out" table no longer names the target's product.
- The owner-words skill has a section "Name only what the factory does", and
  the review-rules skill has check 9, "Every word names what the factory
  does".
- New gate `tests/unit/FactoryWords.Tests.ps1`: it fails when a tracked file
  holds a known product word of a target.
  It first proves that it finds each planted word and the first target's
  name, and leaves alone ordinary words with the same letters.
- `docs/design.md`: design rule 10 (any project, any tools); section 1 names
  no target; every target fact (CI runners, paid tests, version limits, a
  second public repository) is a setting with a default; the first target's
  measured numbers are gone; section 13, the bootstrap; section 10 stage 0
  proves it in `factory-sandbox` (an existing project) and in a new empty
  repository, `factory-sandbox-new`, made with the owner's approval.
- New item SF-BOOTSTRAP-1 builds the bootstrap.
- The gate also fails on the first target's repository names.
- `tools/Update-SfCopilotInstructions.ps1` was run; the generated files match.