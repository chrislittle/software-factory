# SF-PRODUCT-NAMES-1: the factory uses the product names as Claude and GitHub write them now

**DONE 2026-11-29.** PR: docs/sf-product-names-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-PRODUCT-NAMES-1** | 2026-11-29. **The documents say cloud scheduled task and Copilot cloud agent, the names Claude and GitHub use now** |

## What it is

CLAUDE.md hard rule 9: only real terms. The review read on 2026-11-29:

- Claude's page says "scheduled tasks, formerly routines"
  (https://code.claude.com/docs/en/routines.md).
- GitHub says "Copilot cloud agent"
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api).

The owner-words skill, the catalogue, `docs/design.md` and the app still say
"routine" and "Copilot coding agent". Read both pages again with the date,
then change the names in every place (search the whole repository for the
old names), run `tools/Update-SfCopilotInstructions.ps1`, and keep catalogue
keys stable or say how old registries read.

## What it must prove

- A search of the repository finds the old names only where a sentence says
  "formerly".
- The registry reader still reads a registry with the old keys, or refuses
  it by name: a Pester test.
- The CopilotInstructions test passes after the skill change.

## Done (2026-11-29)

**The facts, read again on 2026-11-29:**

- https://code.claude.com/docs/en/routines.md: the title is "Automate work
  with scheduled tasks". It says "A cloud scheduled task, formerly a
  routine". Its section "Where the name routines still appears" lists the
  app labels in some accounts, the web address `claude.ai/code/routines`,
  the `/routines` command, the fire API and an organization setting.
- https://code.claude.com/docs/en/scheduled-tasks.md: "scheduled tasks" there
  also means session tasks (`/loop`) and Desktop scheduled tasks. So the
  factory says "cloud scheduled task", never "scheduled task" alone.
- https://github.blog/changelog/2026-04-01-research-plan-and-code-with-copilot-cloud-agent/:
  "Copilot cloud agent (formerly known as Copilot coding agent)".
- https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api:
  the title is "Using Copilot cloud agent via the API".
- GitHub also has a newer "Copilot in the cloud" experience (changelog of
  2026-10-28), and the old "about cloud agent" page now shows it. No page
  says that this name replaces the agent, so the factory did not use it.
  SF-COPILOT-CLOUD-1 holds the question.

**What changed (word changes only):**

- "routine" became "cloud scheduled task", and "Copilot coding agent" became
  "Copilot cloud agent", in CLAUDE.md, AGENTS.md, README.md, `docs/design.md`,
  `docs/owner-actions.md`, the skills owner-words, az-cli-traps,
  review-traps, security-review and schemas-and-contracts, and the saved
  agent sf-security-reviewer. Each document that a reader may know by the
  old name has the old name once, in brackets ("formerly ...").
- The owner-words skill has a new rule: when a vendor renames a product, use
  the new name, write the old one once in brackets, and keep identifiers.
- `docs/design.md` section 14.5 holds both sources with the date, and says
  which places keep the old name. The edits in sections 5 and 7 are word
  changes inside existing lines, so the merge with feat/sf-step-input-1
  stays clean where that branch does not change the same lines.
- `tools/Update-SfCopilotInstructions.ps1` wrote `.github/copilot-instructions.md`.
- `src/app` has no old name in its own text. It shows the catalogue's
  display names, which SF-PRODUCT-NAMES-2 changes.

**What keeps the old name, on purpose:** identifiers, catalogue keys
(`routines-coordinator`, `copilot-coding-agent`), the folder `src/routines/`,
label names, file names, JSON fields, item IDs (SF-ROUTINE-PROBES-1) and web
addresses. A registry written before the rename therefore reads unchanged.
Dated records keep the name of their day: `docs/progress.md`,
`docs/reviews/`, `docs/schema-changes.md` and closed items.

**Tests:** `tests/unit/ProductNames.Tests.ps1` (30 tests, new). It scans
CLAUDE.md, AGENTS.md, README.md, the design, the owner actions, every skill,
every saved agent, the generated Copilot files and `src/app` for an old name
outside "formerly", an identifier, a path, an item ID, a web address or a
code span. It proves its matcher on planted texts (6 caught, 9 left alone,
one line number). It checks each renamed document has the bracket. It reads
the bootstrap catalogue through the factory's registry reader and checks the
old keys are there. The gate found two old names that the first pass missed
(schemas-and-contracts and the generated Copilot file). The docs were changed
before the test was written; mutations M1, M5, M8, M9 and M10 put the old
text back and show the test fails on it.

**Mutation checks: 10 applied, 10 caught.**

- M1 an old name back in `docs/design.md`: caught.
- M2 no "formerly" exemption in the matcher: caught (4 tests).
- M3 no protected spans: caught (4 tests).
- M4 no Copilot pattern: caught (2 tests).
- M5 CLAUDE.md loses its bracket: caught.
- M6 the catalogue key `copilot-coding-agent` renamed: caught.
- M7 the Copilot pattern reads one line only: caught (the wrapped text).
- M8 the old Copilot name back in owner-words: caught.
- M9 README.md loses its bracket: caught.
- M10 an old name back in README.md: caught.

**Review round (sf-reviewer, SHIP with 4 notes, each fixed):**

1. The matcher let a hyphenated old name through ("per-routine"). Now a
   hyphen in front no longer protects a token. A token is an identifier
   only when the old name follows `_ / .`, or when `- _ / .` and a letter
   or digit follow it. A planted text was added. M11 and M12: caught.
2. A "formerly" within 40 characters let a second old name through. Now
   only the old name straight after "formerly" (with "known as" or "a") is
   allowed. Two planted texts were added. M13 and M14: caught.
3. README.md said "that page", which could mean the README. It now says
   "the claude.ai page".
4. `docs/owner-actions.md` said "cloud scheduled task environment". The
   vendor's term is "cloud environment" (routines.md, "Edit cloud
   environment", read 2026-11-29). It now says "cloud environment".

Mutations after the review: 14 applied, 14 caught. The test file has 35
tests.

**Gates run:** ProductNames, FactoryWords, NoLiveIdentifiers, SourceHygiene,
Ledger, CopilotInstructions, ReadmeQuickStart, the node tests, and the full
suite.

**Filed for what was left out:**

- SF-PRODUCT-NAMES-2: the catalogue's display names, the bootstrap messages,
  the schema descriptions, `src/routines/README.md`, the coordinator prompt,
  the open items' board lines and the tests that match these texts.
- SF-COPILOT-CLOUD-1: whether "Copilot in the cloud" changes how an assigned
  issue starts the Copilot cloud agent, and which name GitHub keeps.
