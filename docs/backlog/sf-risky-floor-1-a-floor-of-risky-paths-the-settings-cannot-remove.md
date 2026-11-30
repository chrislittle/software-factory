# SF-RISKY-FLOOR-1: a built-in floor of risky paths that the settings file can add to and never remove from

**DONE 2026-11-30.** PR: feat/sf-risky-floor-1. Filed 2026-11-30 from review finding SR-03 (High) of the independent review. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RISKY-FLOOR-1** | 2026-11-30. **A change to CLAUDE.md, AGENTS.md, CONTRIBUTING.md, .claude, .github or .factory always needs the security pass, whatever the settings say** |

## What it is

Review finding SR-03 (High): a builder's branch can change the files that
a reviewer obeys: `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md` and
`.claude/**`. None of them was risky by default. The bootstrap's default
settings (`BootstrapPlan.ps1`) name only `.github/**` and `.factory/**`. A
settings file with both risky lists empty was accepted, and then nothing
was risky at all, `.github/**` included.

The fix, design first (design section 5, Merging, "The floor of risky
paths"): the factory's one classifier (`Test-SfRiskyPath`) holds a built-in
floor. The settings file can add to it and never remove from it. The guard,
the merge command plan and routing all use that classifier, so each gets
the floor. The floor is for the security pass only, not for the layer-2
scan.

Second part: the reviewers take their agent definition and rules from the
default branch, not from the branch under review. The template text changes
here. The start scripts that must hold to it do not exist yet, so that part
is SF-REVIEWER-RULES-FROM-MAIN-1 (the rules commit) and SF-REVIEWER-RULES-CHECKOUT-1
(the start script that makes the checkout).

## What it must prove

- The guard refuses a pull request that changes `CLAUDE.md`,
  `.claude/agents/reviewer.md`, `src/CLAUDE.md` or `AGENTS.md` with no
  security pass, also when the settings list no risky path.
- The settings file cannot remove a floor entry.
- Routing sends a job whose Paths line names such a path to the PC builder.
- A path off the floor is not risky.
- A mutation of each rule makes a test fail.

## Done (2026-11-30)

**What changed.**

- `docs/design.md` first: section 5, Merging, has a new bullet "The floor
  of risky paths". It lists the floor and says that the settings add and
  never remove. It says the floor is for the security pass only, not for
  the layer-2 scan, because the layer-2 scan is the owner's own scan.
  Section 7 (How the coordinator routes a job) says how routing uses the
  floor. The settings section says that the one classifier reads the file
  and the floor.
- `Get-SfRiskyPathFloor` (new, `Private/settings/`) gives the floor:
  `.github/**`, `.factory/**`, `.claude/**`, `CLAUDE.md`, `**/CLAUDE.md`,
  `AGENTS.md`, `**/AGENTS.md`, `CONTRIBUTING.md`. `.github/copilot-instructions.md`
  is under `.github/**`. No field of the settings file reaches the list.
- `Test-SfRiskyPath` adds the floor to `risk.securityPassPaths`, and never
  with `-Layer2Scan`. The guard, the merge command plan
  (`MergeCommandPlan.ps1`) and routing call it, so each gets the floor. No
  file of another open branch changed.
- Routing (`Test-SfRouteEntryRisky`): rules 1 and 2 get the floor through
  `Test-SfRiskyPath`. Rules 3 and 4 get each floor pattern with a literal
  head. `**/CLAUDE.md` and `**/AGENTS.md` have no literal head, so they
  count by rules 1 and 2 only: by rule 4 they would make every job risky.
  A job that names only a folder and changes a `CLAUDE.md` in it can go to
  a cloud builder; the guard still refuses its merge without the security
  pass.
- The reviewer templates (`Templates/bootstrap/agents/reviewer.md` and
  `security-reviewer.md`) say: "Read the repository's rules from the
  default branch, not from the branch under review." The security reviewer
  template also names the floor as a reason for the pass.

**This changes a refusal of the guard** (hard rule 12): the security pass
refusal now applies to more paths. The owner runs a Claude Security branch
scan.

**Tests.**

- `Settings.Tests.ps1`: the old test "no risky path in the file: nothing is
  risky" is rewritten to the new rule, with a comment. A new Describe: the
  floor is the exact list; each floor path is risky with both lists empty
  (16 paths, with case, `./` and `\` forms); every floor path stays risky
  with other paths in the settings; a pattern like `!CLAUDE.md` removes
  nothing; a settings field `risk.floor` is refused by the reader; 8 paths
  off the floor are not risky; the floor does not make a path need the
  layer-2 scan.
- `Guard.Tests.ps1`: the guard refuses a change to `CLAUDE.md`,
  `.claude/agents/reviewer.md`, `src/CLAUDE.md`, `AGENTS.md`,
  `CONTRIBUTING.md`, `.github/copilot-instructions.md` and
  `.factory/settings.json` with no security pass, with both lists empty and
  with other paths; a file renamed out of `AGENTS.md`; allows a floor path
  with a CLEAN pass; allows a path off the floor with no pass; a floor path
  needs no layer-2 scan record.
- `Route.Tests.ps1`: 12 Paths entries on the floor go to the PC builder with
  no risky path in the settings; 5 entries off the floor (folders `src` and
  `docs` included) go to the first cloud builder; a stand-in floor with a
  deeper literal head makes the folder above it risky (rule 3).
- `Bootstrap.Tests.ps1`: both reviewer agent files that the bootstrap writes
  hold the sentence.

**Mutation checks: 16 applied, 16 caught.**

1. The floor removed from `Test-SfRiskyPath`: caught (37 failed).
2. to 9. Each of the 8 floor entries removed, one at a time: each caught by
   the exact-list test and by at least one path test (3 to 6 failed each).
10. The floor only when both settings lists are empty: caught (10 failed).
11. A settings pattern `!<path>` takes the path off the floor: caught.
12. The floor applied to the layer-2 scan too: caught (19 failed).
13. Routing matches the settings lists only, not the classifier with its
    floor: caught.
14. Routing leaves the floor out of rules 3 and 4: caught.
15. Routing counts the floor patterns with no literal head by rule 4:
    caught (15 failed).
16. The sentence removed from the security reviewer template: caught.

**Left out, each its own item.**

- SF-REVIEWER-RULES-FROM-MAIN-1, now SF-REVIEWER-RULES-CHECKOUT-1: the reviewer start scripts must start the
  reviewer with the agent definition and rules of the default branch. The
  start scripts do not exist yet (SF-WORKTYPE-SCRIPTS-1). The item file is
  filed by the branch docs/sf-security-review-1, not by this branch, so the
  ID is not filed twice.
- SF-APP-RISKY-FLOOR-1 (filed here): the app lists only the settings file's risky paths,
  and says "None" when both lists are empty, while the floor still applies.
