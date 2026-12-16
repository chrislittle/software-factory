# SF-QUICK-START-2: the bootstrap's Your actions tell the owner how to make the coordinator routine

**OPEN.** Filed 2026-11-29 by SF-QUICK-START-1. Kind: code and sandbox run.

> **Open board** | Open work | 85 | **SF-QUICK-START-2** | **The bootstrap sets the routine coordinator on, but its Your actions do not say how to make the routine** |

## What it is

With `-Tools claude` or `-Tools both`, the bootstrap sets the Claude Code
routine coordinator on. Its Your actions ask for the Claude GitHub App and
for `coordinator.lockIssue`, but no line says how to make the routine. Today
only `README.md` and `src/routines/README.md` say it. The routine form on
claude.ai adds every connector by default (measured, design section 5).

- Your actions get one line when the routine coordinator is on: the prompt
  file `src/routines/coordinator.prompt.md` with `<owner>/<repo>` replaced,
  the two repositories, the triggers, and "Remove every connector".
- When the GitHub Actions coordinator is on, the line names the workflow the
  bootstrap wrote.

It waits for SF-COORDINATOR-1, which proves the routine.

## What it must prove

- A Pester test: a bootstrap plan with the routine coordinator on has the
  Your actions line with the prompt file and "Remove every connector"; a plan
  with the GitHub Actions coordinator on names the workflow instead.
- A mutation check removes each line, and a test fails.
- A person who has not seen the factory follows `README.md` and Your actions
  alone in `factory-sandbox-new`, and the coordinator moves one job.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 9 (should fix): the setup is too heavy for a new team. Your actions has 16 to 18 lines; the setup needs 4 to 6 GitHub Apps, 5 environments, a token that expires, and cloud scheduled tasks made by hand; Your actions sends the owner to this repository's build log by action number (`BootstrapPlan.ps1:1168,1256,1279,1320`). This item covers one task only. The whole setup is SF-SETUP-LEVELS-1, SF-OWNER-SETUP-GUIDE-1 and SF-PLAN-TABLE-1.