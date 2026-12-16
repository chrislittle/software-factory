# SF-WORKTYPE-GATE-IDENTITY-1: the bootstrap finds the Copilot cloud agent by its fields, not by its key

**OPEN.** Filed 2026-12-16 by the review of SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1. Kind: code.

> **Open board** | Open work | 137 | **SF-WORKTYPE-GATE-IDENTITY-1** | **The bootstrap finds the Copilot cloud agent by its fields, so a changed entry can get its scripts without its start workflow** |

## What is wrong

The bootstrap splits the work types in two. The Copilot cloud agent gets its
scripts only with the Copilot start workflow, when its environment is ready.
Every other work type gets its scripts from the general plan.

The split finds the Copilot cloud agent by its `runsOn` and `needs` fields
(`Test-SfCopilotAgentWorkType`, `BootstrapPlan.ps1`). The catalogue lookup
next to it uses the key. Suppose the target's own registry changes `runsOn`
on the `copilot-coding-agent` entry. Then the general plan writes the three
scripts of that entry without the start workflow. The scripts do nothing
without the workflow, so the impact is low. The owner must make that change
by hand.

## What it must prove

- Both sides of the split use one identity: the catalogue key.
- A Pester test changes `runsOn` on the `copilot-coding-agent` entry in the
  target's registry, and the general plan still writes none of its scripts.
- A mutation that goes back to the fields fails that test.