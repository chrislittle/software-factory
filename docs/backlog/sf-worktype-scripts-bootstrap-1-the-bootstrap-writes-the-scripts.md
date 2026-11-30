# SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the bootstrap writes the scripts of the work types that are on

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Stage 1: pieces | 53 | **SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1** | **The bootstrap writes a registry that names scripts, and writes none of them** |

## What it is

Design section 13, step 5. The bootstrap pull request holds the registry,
and the registry names a start, a status and a stop script for each work
type. The bootstrap writes none: no script template exists. Since
SF-WORKTYPE-SCRIPTS-1 it says so in Your actions, and the readiness line
"Work-type scripts" is Missing after a new install.

The templates come from the items of each place: SF-WORKER-START-CLOUD-1,
SF-WORKER-START-GITHUB-1, SF-REVIEWER-RULES-CHECKOUT-1 and, for a PC work
type that an owner sets on, SF-WORKER-START-PC-1. This item is the common part, as `agentFile`
is for the agent definitions.

## What it must prove

- The catalogue names the script templates of each entry, so a new entry
  needs no code.
- The bootstrap pull request holds the three scripts of each work type that
  is on and gets a start record. A test reads the plan's files.
- A script the target already has is never changed; when its text is not
  the template's, Your actions says so.
- After the pull request, `Get-SfWorkTypeScriptProblem` finds no problem
  for the plan's own registry, and the Your actions line is gone.
- A template holds no call that leaves the process outside the module's
  boundary folder (CLAUDE.md hard rule 2), and `Boundary.Tests.ps1` reads
  the templates.
- A second run changes nothing.
