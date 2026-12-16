# SF-WORKTYPE-STARTER-SET-1: the install gives a small built-in starter set of work types whose scripts all exist

**DONE 2026-12-16.** PR: feat/sf-worktype-starter-set-1-first-run-set. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 13). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKTYPE-STARTER-SET-1** | 2026-12-16. **A new install sets on only the starter set of the first run, and every other work type is off** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 13) found
that the work-type catalogue has 18 entries that name 54 scripts (`main` at
c2fc9f2). 12 of the scripts exist, and the install copies none. So a new
install has a registry whose work types cannot start a worker (finding 2).

SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 makes the install write the scripts, and
SF-WORKTYPE-SCRIPTS-ROLES-1 covers roles with no start record. No item
makes the set small enough to prove.

## What to do

- Choose a starter set: the fewest work types that move one job from a job
  ticket to a merge (a builder, a reviewer, a decider), each with all its
  scripts.
- Make the install write only the starter set, unless the owner adds more.
- Mark each other catalogue entry "to prove" until its scripts exist and a
  probe passed (SF-REGISTRY-PROOF-1).

## What it must prove

- A unit test: each script that a starter set entry names exists in the
  module.
- A unit test: a new install's registry holds only the starter set.
- The first end-to-end run of SF-FLOWS-1 uses only the starter set.

## Done (2026-12-16)

Design section 7 changed first ("The starter set"), in the same branch.
Section 13 step 3 and the other places that named the old set changed too.

**What changed.**

- The catalogue (`Templates/bootstrap/work-types.catalog.json`, still
  `work-types` v3: no schema change) sets on only the starter set of the
  first run (SF-FIRST-RUN-LIST-1): the GitHub Actions coordinator, the
  decider workflow, the Claude cloud builder, the Claude cloud reviewer and
  the Claude cloud security reviewer. The merge is the owner's merge command
  (`mergeCall`, unchanged).
- Three new entries: `decider-workflow` (proof `not-built`, so the install
  keeps it off until SF-DECIDER-WORKFLOW-1), `claude-cloud-reviewer` and
  `claude-cloud-security-reviewer` (proof `to-prove`, on Anthropic's cloud,
  with no `measuredBy`: the owner accepts them by name).
- Every other entry is off. The PC Claude reviewers moved from `proven` to
  `to-prove` (SF-REGISTRY-PROOF-1: their start scripts do not exist). The
  Claude Security release scan stays on: the release security scan is a
  required role, and the starter set has no other choice for it.
- `-Tools` accepts only the measured to-prove work types that the catalogue
  sets on. Before, `-Tools claude` also set the routine coordinator and the
  routine decider on, and the routine coordinator won.
- The decider role does not stop the install. It waits: no decider counts
  before the decider workflow is built, and each job with a missing job fact
  already waits for the owner.
- Your actions says when the factory has no templates of a missing script at
  its catalogue path: "The factory has no script templates for the Claude
  cloud reviewer and the Claude cloud security reviewer yet. The bootstrap
  cannot write these scripts." (two sentences since review round 1).

**What is not proven here.** The first end-to-end run with only the starter
set belongs to SF-FLOWS-1 (a note there says so). The Claude cloud reviewers
have no script templates: SF-CLOUD-REVIEWERS-1 writes them. The unit test
names those six scripts as pending with that item, and fails when one of
them appears without the list changing.

**Tests.** `tests/unit/StarterSet.Tests.ps1` (new, 28 test blocks, 30 tests):
the catalogue's on set, the proof of each entry, the scripts each starter
entry names, `-Tools` acceptance, the role check, the install plan and Your
actions. Older tests in Bootstrap, ActionsBootstrap, CopilotStartBootstrap,
InstallNovice, BootstrapRun, Registry, ModelFamily, WorkTypeScriptBootstrap,
WorkerScripts, FactoryReady, ReadmeQuickStart and Coordinator now name the
work types that the starter set leaves off. Each changed rule has a comment
that names this item.

**Mutation checks: 10 applied, 10 caught.** The PC Claude reviewer on; the
GitHub Actions coordinator off; the Claude cloud reviewer `proven`; the
decider workflow `to-prove`; the PC Claude reviewer `proven`; `-Tools`
accepting entries that are off; the decider role required; the template
reason with no template check; the template reason with no path check; the
template reason dropped. Two of them (the template check and the path check)
survived at first. Two tests were added, and both mutations were caught.

**Documents.** `docs/design.md` (sections 3a, 7, 13 and the decision table),
`docs/architecture.md`, `docs/user-guide.md`, `docs/agent-guide.md`,
`docs/owner-actions.md` and `README.md` (the quick start). Notes in
SF-BOOTSTRAP-PLAN-KEY-1, SF-REVIEWERS-OFF-PC-1, SF-CLOUD-REVIEWERS-1,
SF-REGISTRY-PROOF-1, SF-DECIDER-WORKFLOW-1 and SF-FLOWS-1.

**New items.** SF-WORKTYPE-STARTER-SET-COPILOT-1 (a starter set for the
owner who has only GitHub Copilot) and SF-README-TOOLS-PICTURE-STARTER-1
(the README's picture of the tools still shows the old set).

**Review round 1 (2026-12-16): FIX FIRST, 4 must-fix and 4 notes. All fixed.**

- `docs/design.md`: a sentence in section 7 stopped at "(The starter set,".
  It ends with "below)." now.
- `docs/design.md` (the decider GitHub App's key) still said that the
  bootstrap sets the Claude reviewers on the PC. It says that a new install
  sets no work type on the PC, and that the wait applies to an older
  install. A search of every document for the old claim found no other one.
- `docs/user-guide.md`: an old sentence about the PC reviewers' templates
  contradicted the line before it. It is gone.
- The help of `tools/Install-SfFactory.ps1` and `Invoke-SfBootstrap` said
  that no work type key is needed, and an example stopped. The help names
  the two reviewer keys, and both examples of each help now plan. A new test
  plans each help example, and checks that the -Tools help names each
  starter work type that -Tools does not accept.
- Note: the decider reason listed every decider tool. The role check now
  says "Only an answer of the GitHub Actions decider workflow counts", then
  that it is not built yet, or that it is off. The catalogue name of
  `decider-workflow` is "GitHub Actions decider workflow" now.
- Note: the template sentence had 26 words and two facts. It is two
  sentences now.
- Note: the note "You chose -Tools X. The bootstrap did not find ..." could
  not be reached with the shipped catalogue. A test with a planted catalogue
  (the Copilot cloud agent in the starter set, not found) reaches it.
- Note: the first-run list has the "Built on 2026-12-16" line for rank 3.

**Mutation checks of round 1: 6 applied, 6 caught.** The decider role with
no place; the place that always reads not built; the place check for every
role (caught by a failed test that throws in the role check); the -Tools
not-found note removed; an old help example that stops; the -Tools help
with no reviewer key.