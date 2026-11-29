# SF-WORDS-1: the factory names no target and only what it does, and goes into any repository

**DONE 2026-11-29.** PR: chore/schema-changes-wording.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORDS-1** | 2026-11-29. **The factory names no target and only what it does; the design says it goes into any repository with any tools.** |

## What it is

The rules were first copied from an earlier project's repository. Some of the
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
  It first proves that it finds each planted word and the earlier project's
  repository name, and leaves alone ordinary words with the same letters.
- `docs/design.md`: design rule 10 (any project, any tools); section 1 names
  no target; every target fact (CI runners, paid tests, version limits, a
  second public repository) is a setting with a default; the earlier project's
  measured numbers are gone; section 13, the bootstrap; section 10 stage 0
  proves it in `factory-sandbox` (an existing project) and in a new empty
  repository, `factory-sandbox-new`, made with the owner's approval.
- New item SF-BOOTSTRAP-1 builds the bootstrap.
- The gate also fails on the earlier project's repository names.
- `tools/Update-SfCopilotInstructions.ps1` was run; the generated files match.

### Review: FIX FIRST, 4 must fix, 3 should fix, 6 notes

The independent review (`sf-reviewer`) read the first commit and returned
FIX FIRST. What happened to each finding:

MUST FIX

1. **"GitHub Copilot only" in design rule 10 was false.** The coordinator,
   the decider, the reviewers, the release scan and the app all needed
   Claude. Fixed in the design: new section 3a, "Roles and the tools that can
   fill them". Each role has its choices and what version 1 proves: the
   coordinator (routines, or the Azure Functions app, which needs no Claude),
   the decider (a routine, the Claude API, or Copilot CLI: to prove), the
   builders, the reviewers (Claude, or Copilot code review and a Copilot CLI
   reviewer: to prove), the release scan (Claude Security, or the target's
   own code scanning). It lists what an owner with only GitHub Copilot has in
   version 1. Rule 10 now points at section 3a. Section 10 stage 1 adds the
   Copilot CLI decider probe and the Copilot reviewers to the review bake-off;
   SF-DECIDER-1 and SF-REVIEW-BAKEOFF-1 say what each must prove. Section 11
   says the app is a Claude desktop artifact in version 1 and that the factory
   runs the same without it. New item **SF-APP-ANY-1** (OPEN, Open work): a
   viewer that needs no Claude. Section 13 step 3 checks that every role
   (coordinator, decider, a builder, a reviewer) has a choice that is on, and
   stops and names the missing role; SF-BOOTSTRAP-1 says the same.
2. **Section 13 left out the factory's GitHub App.** Fixed: step 6, Your
   actions, has the owner make or install it, with the exact steps and the
   permissions section 5 needs; merging waits until it is installed.
   SF-BOOTSTRAP-1 must prove it.
3. **An existing backlog in another format had no way to item files.**
   Fixed: the bootstrap lists the entries (issues or files); on the owner's
   approval, one import pull request writes one item file per entry with a
   link back to the source; from then on the item file is the spec, and intake
   sorts each. SF-BOOTSTRAP-1 must prove it, and that a second run imports
   nothing twice.
4. **Words left from one project.** Fixed in `docs/design.md`: the target's
   users and the target's user documentation (section 4a), "a defect that
   reaches the target's users" (section 8), "as today" removed (section 3),
   section 9 steps 6 and after are the target's own release workflows named in
   its settings file, with the two-repository case as one example; the
   "Fixed" and "On-demand" runner column is gone, and each work type names the
   target's CI runners from its settings file (section 7, and rule 9). In the
   items: SF-REGISTRY-1 "a tool only the PC has"; SF-VERSIONS-1 "paid test";
   SF-SCAFFOLD-1 left-out row without the earlier project's framing;
   SF-SANDBOX-1 adds `factory-sandbox-new` and "the factory's item format";
   SF-SETTINGS-1 adds the CI runners, what a paid test is, which release steps
   apply, which tool fills each role, and the Azure region.

SHOULD FIX

- **"The target repository" meaning where the rules came from**: reworded to
  "an earlier project" in AGENTS.md, the az-cli-traps, powershell-traps,
  review-traps, security-review and writing-tests skills, the ledger README,
  SF-SCAFFOLD-1, and the comments of the tests and tools. Each place that
  means the repository the factory works on stays as it was.
- **The SAML line in az-cli-traps** is now a general fact about organizations
  with SAML single sign-on, marked as measured in an earlier project.
- **The words gate**: every list entry has its own planted text, tested by
  index (each of the 11 entries, the two the review named included), and a count test fails when a
  new entry has no planted text. The separate repository-name entry is
  removed: its first word is in the first entry, so it could never be the only
  match; a comment says so, and a test proves the first entry catches the
  name. New entries: `\blab\b`, `\boperators?\b`, `\bcustomers?\b`. Every hit
  was reworded (design.md, SF-SCAFFOLD-1, SF-VERSIONS-1, the comments of
  SourceHygiene.Tests.ps1 and _CodeOnly.ps1). The owner-words skill says to
  call them "the target's users"; review-rules check 9 asks that a sentence
  about one tool matches section 3a.

NOTES

- Section 13's `CI result` pointer now names section 5 and the factory's
  AGENTS.md section 3.
- Hard rule 14: how the bootstrap reads the Copilot coding agent and a
  routine's reach from GitHub, and the Claude GitHub App and routine
  connection steps, are each marked "to prove" in section 13 and are probes in
  SF-BOOTSTRAP-1.
- The tool check reads the PC it runs on; the owner confirms the PC work types
  in Your actions.
- STE: section 13 is a list of steps, not a table with an 80-word cell; "turn
  on/off" became "set on/off" or "is off"; "clean-up" became "removal".
- The branch-rules sentence (section 5 and SF-GUARD-1): the guard is the gate
  whatever the target's plan enforces; whether a plan enforces branch rules is
  not verified.
- One owner's setup is now stated as his current settings: the region is a
  setting, the Claude plan and its API credit are "the owner's current plan",
  and scripts deploy from a PC the owner chooses. The reviewer's memory became
  the review-traps skill in the repository.

Tests after the fix round: FactoryWords (16), Ledger, CopilotInstructions,
SourceHygiene, NoLiveIdentifiers, CodeOnly and CiResult pass;
`tools/Update-SfCopilotInstructions.ps1` was run. Mutation checks on the
words gate: 15 applied, 15 caught: each of the 11 entries set to match
nothing (its planted test fails); entries 8 and 9 without word bounds, and
entry 10 cut to its first six letters (the ordinary-words test fails); a 12th
entry with no planted text (the count test fails).

### Re-review: FIX FIRST, 2 must fix, 1 should fix, 3 notes

1. **Copilot code review could not give the SHIP the guard needs.** The step
   table reviews before the pull request exists, and Copilot code review reads
   only a pull request. Fixed in design section 5: for such a reviewer the
   coordinator opens a draft pull request at Building to Review; the verdict
   is the reviewer's own `Verdict:` line, mapped by a fixed rule; no verdict
   line means no verdict, and the job waits for the owner; "no must-fix
   comment" is never SHIP; a push after the review makes it old. The whole
   path is to prove in the review bake-off (section 10 and
   SF-REVIEW-BAKEOFF-1). Section 3a now has the security reviewer and the
   layer-2 scan: without Claude, version 1 has neither, so a job on a risky
   path, or one that needs a layer-2 scan, waits for the owner. A Copilot CLI
   security reviewer is to prove.
2. **One owner's setup in two items**: SF-CLOUD-BUILDER-1 says "the owner's
   Claude plan"; SF-FUNCTION-FALLBACK-1 says scripts deploy from a PC the owner
   chooses.
3. **The words gate failed ordinary code comments.** Entry 9 now matches only
   the project phrases ("the" or "a/an" before the word, and the manual
   phrase). A new test proves a code comment with the software word passes;
   two more planted texts cover the other phrases. The reworded comment in
   `tests/unit/_CodeOnly.ps1` stays: its old text held one of the project
   phrases. Mutation checks: 3 applied, 3 caught (the broad word back, the
   manual phrase removed, only the manual phrase).
4. Notes: section 13 step 3 adds the release security scan, and says a "to
   prove" choice is not on until its probe passed (the owner can set it on
   knowingly, and the bootstrap says it is unproven); the App's need for write
   access to issues to set labels is to prove, measured by the App probe;
   when the existing backlog is GitHub issues, each original issue becomes the
   job ticket. SF-BOOTSTRAP-1 says the same.
