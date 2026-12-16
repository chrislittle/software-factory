# SF-MODEL-FAMILY-GEMINI-1: the model family rule knows only Claude and GPT, so a Gemini reviewer reads as Not known

**DONE 2026-12-16.** PR: feat/sf-model-family-gemini-1-gemini-family. Filed 2026-12-16 by SF-REVIEW-MODE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODEL-FAMILY-GEMINI-1** | 2026-12-16. **The model family rule gives Gemini for a Gemini model, and reads the model ids of the tools for Claude, GPT and Gemini** |

## What is wrong

`Get-SfWorkTypeModelFamily` (`src/SoftwareFactory/Private/registry/ModelFamily.ps1`)
gives a family only for model names of the form "Claude <Name> <version>"
and "GPT-<version>". The Copilot cloud agent runs Gemini models too: another
session chose `gemini-4-carbon` at assignment (SF-MODEL-CHOICE-1, Measured
outside the sandbox). A work type whose model field names a Gemini model
reads as Not known, so the status comment cannot say whether the builder
and the reviewer share a family, and SF-REVIEW-MODE-1 cannot use it.

## What it must prove

- The rule gives the family Gemini for a model name in the form its maker
  writes it, from a cited source with its date.
- The words of the status comment name the family.
- Tests for a Gemini name, a mixed list with Gemini and another family
  (Not known), and a near-miss name (Not known).
- A mutation check for the new pattern.
- The app reads the family by the same rule, held to one fixture
  (AGENTS.md section 1, point 7), if the app shows the family.

## Sources (read 2026-12-16)

- Google, the Models page of Google AI Studio
  (`https://aistudio.google.com/docs/models`; the older address
  `ai.google.dev/gemini-api/docs/models` moves there). It writes display
  names such as "Gemini 4 Carbon", "Gemini 3.1 Pro" and "Gemini 2.5
  Flash-Lite", with the model codes `gemini-4-carbon`,
  `gemini-3.1-pro-preview` and `gemini-2.5-flash-lite`.
- GitHub, "Supported AI models in GitHub Copilot"
  (`https://docs.github.com/en/copilot/reference/ai-models/supported-models`).
  It lists Gemini 4 Carbon, Gemini 4 Hydrogen and Gemini 4 Neon, in the
  same form.
- GitHub, the agent tasks REST page
  (`https://docs.github.com/en/rest/agent-tasks/agent-tasks`). Its `model`
  field takes ids in lower case: `claude-sonnet-4.6`, `claude-opus-4.6`,
  `gpt-5.2-codex`, `gpt-5.3-codex`, `gpt-5.4`.
- Issue 128 of this repository: a run outside the sandbox gave the Copilot
  cloud agent `gemini-4-carbon` and `gpt-6.1-sol` (SF-MODEL-CHOICE-1).

## Done (2026-12-16)

**What changed.** `Get-SfWorkTypeModelFamily`
(`src/SoftwareFactory/Private/registry/ModelFamily.ps1`) gives a third
family, Gemini, for a display name of the form "Gemini <version> <Name>",
with one or more names, each of which can join two words with a dash. The
coordinator asked for more scope during the build: SF-MODEL-CHOICE-1 will
put the id that a tool takes in the model field. So the rule also reads a
model id in lower case: the maker (`claude`, `gpt` or `gemini`), then parts
joined by dashes, one of which is the version. Each id gives its maker's
family. Anything else stays Not known, as before. `Get-SfModelFamilyName`
is now the one list of families: `Get-SfModelFamilySentence` reads its
known words from it, so the status comment says "The builder and the
reviewer are of one model family: Gemini." and never reads a family the
rule gives as Not known.

**The app.** The app does not show the model family (a search of `src/app`
finds no family text), so no fixture is shared with the app.

**Documents checked.**
- `docs/design.md`: section 7, The model family of a work type, names the
  Gemini form, the id form and the one list. Its other family text
  (sections 4b and 5, the table of what is built, the decisions) and its
  diagrams: checked, no change.
- `docs/architecture.md`: the count of `ModelFamily.Tests.ps1` is 21. Its
  diagrams and the registry folder row: checked, no change.
- `docs/user-guide.md`, `docs/agent-guide.md`, `docs/owner-actions.md`:
  checked, no change (they do not name a model family).
- `schemas/` and `docs/schema-changes.md`: checked, no change. The schema
  says the model field holds "the model, as its maker writes it"; the form
  of the field is SF-MODEL-CHOICE-1's.
- `src/app`: checked, no change.

**Tests** (`tests/unit/ModelFamily.Tests.ps1`, 15 to 21 test blocks, 97
cases):
- 16 names that give a family: Gemini display names (one model, a list, a
  dashed name), Gemini, Claude and GPT ids, and lists that mix an id and a
  display name of one maker.
- 30 near-miss names that give Not known: "Gemini" alone, "Gemini 4", each
  word in the wrong case, a dash for a space, no version, "to be measured",
  Gemini with Claude or GPT (names and ids), `claude`, `gpt`, `gemini`
  alone, `gpt5`, `gpt5.4`, an empty part, a trailing dot, a capital letter
  in an id, a prefix before the maker.
- The sentence: two Gemini families give the fact; Gemini with Claude or
  GPT gives nothing; Gemini with Not known, "gemini" in lower case, and the
  words "Not known" as a family each give the Not known sentence; the
  sentence knows exactly Claude, GPT and Gemini.
- The coordinator and the step table: a Gemini builder with a Gemini
  reviewer (names, then ids) says Gemini at Review; with a Claude reviewer
  it says nothing; with "Gemini" alone it says Not known.

**Mutation checks: 15 applied, 15 caught.** Each one made
`ModelFamily.Tests.ps1` fail (between 1 and 16 failures, no parse error):
1. the Gemini name branch never matches;
2. the Gemini name compare ignores case;
3. the Gemini name with no model name;
4. no dash in a Gemini name;
5. the id branch never matches;
6. an id with no version;
7. the id compare ignores case;
8. no start anchor on the id;
9. no end anchor on the id;
10. a `gemini` id gives Claude;
11. a `gpt` id gives Gemini;
12. no dash before the version of an id;
13. the sentence knows only Claude and GPT;
14. the family word Gemini changed;
15. a list of two families accepted.

**Found on the way, filed.**
- SF-MODEL-FAMILY-STEP-HELP-1: the help of `Get-SfNextStep` still says a
  family can be GitHub Copilot. The step table folder belonged to another
  open branch, so this branch did not change it.
- SF-MODEL-FAMILY-NAMES-1: some names that GitHub and Google write
  (`GPT-5.3-Codex`, `GPT-5.4 nano`, `Gemini 3.8 Flash TTS`, `Gemini
  Embedding 2`) still give Not known. That is the safe answer, but those
  work types cannot show a family.

### Review (2026-12-16)

Independent review: SHIP, 0 must fix, 2 should fix, both fixed in this
branch. The written id rule said more than the code did: the design and the
help now say that the version is digits with dots, and that every other
part is letters only and never a maker's name or "or" or "and", so one name
or id cannot name two makers. The rule now refuses such a word in an id and
in a Gemini name. Eight near-miss cases pin it (105 cases in all). Mutation
checks of the fix: 4 applied, 4 caught (each new refusal removed; the part
after the version widened to digits). Ids with a dash inside the version
are noted in SF-MODEL-FAMILY-NAMES-1.
