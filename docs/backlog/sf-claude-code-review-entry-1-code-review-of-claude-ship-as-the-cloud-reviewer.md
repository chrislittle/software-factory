# SF-CLAUDE-CODE-REVIEW-ENTRY-1: the catalogue has an entry for Code Review of Claude Ship as a cloud reviewer

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: work types.

> **Open board** | Open work | 110 | **SF-CLAUDE-CODE-REVIEW-ENTRY-1** | **An owner with a Team or Enterprise plan cannot choose Code Review of Claude Ship as the cloud reviewer, because the catalogue has no entry for it** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that Code Review of Claude Ship fits the reviewer role in
Anthropic's cloud, to prove. It starts when a pull request opens or at a
push, with nothing pressed and with no PC. It needs a Team or Enterprise
plan, and usage credits pay for it by tokens
(https://code.claude.com/docs/en/code-review and
https://code.claude.com/docs/en/code-review-costs, read 2026-12-04).

The work-type catalogue
(`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`) has no
entry for it. Its GitHub Copilot match, Copilot code review at Max, has
one.

It is a reviewer that reads only a pull request (design section 5). It
writes a check run named `Claude Code Review` on the head commit, not the
record line that the guard reads. So the entry needs a fixed rule that
makes the record from the check run. Claude's page gives that rule
(https://code.claude.com/docs/en/code-review-pull-requests, Read the result
from a script, read 2026-12-04):

- the title starts with `Code review not repeated`: findings are still
  open, so the verdict is FIX FIRST;
- the title ends with `no new changes`: no Important finding is open;
- the `normal` count is above zero: FIX FIRST;
- the severity line is missing: no verdict. The job waits for the owner.

## What it must prove

- One catalogue entry: Claude Code Review, role reviewer, place
  `anthropic-cloud`, to prove, off. It says what pays for it (usage credits
  of the owner's Claude organization) and that it needs a Team or
  Enterprise plan. Its sample and the contract tests pass.
- The schema version: look at `schemaVersion` in the other open branches
  before you take one. If the entry needs a new field, the change has its
  entry in `docs/schema-changes.md`.
- A pure function maps one check run (name, title, text, head commit) to
  SHIP, FIX FIRST or Not known, by the rule above. Each case has a test and
  a mutation check. A missing line, a line that does not parse and a check
  run for another commit are each Not known.
- The entry stays to prove until SF-CLAUDE-CODE-REVIEW-PROBE-1 passes. The
  guard does not read the check run before that probe says who can write
  it.
- The tool parity test of SF-TOOL-PARITY-1 counts this entry as the Claude
  cloud reviewer choice.
- Design sections 3a and 7 name the entry.
