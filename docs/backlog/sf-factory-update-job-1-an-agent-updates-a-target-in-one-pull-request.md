# SF-FACTORY-UPDATE-JOB-1: an AI agent takes a target to a newer factory release in one pull request that the guard checks

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: design, code and a sandbox run. Waits for the scope freeze to end (design section 14.10), and for SF-FLOWS-1, releases (SF-FACTORY-RELEASES-1) and the moves (SF-SCHEMA-MOVES-1).

> **Open board** | Open work | 84 | **SF-FACTORY-UPDATE-JOB-1** | **A newer factory reaches a target by a pull request that the owner merges himself, and the guard never checks it** |

## What is wrong

Design section 15, The update job. Today the owner runs the install again.
It opens a pull request from the branch `factory/bootstrap`, and the owner
merges it by hand. The guard does not check it. It updates the module copy
and one settings version. It does not update the registry, the coordinator
workflow, the agent definitions, the rule files or the start scripts.

## What to build

- An update command of the module. It is rules in code, with a plan-only
  mode. It writes the changed files into a checkout of the job branch, and
  it makes no call to GitHub for them. It uses the plan code of the
  bootstrap (`Get-SfModuleCopyPlan`) and the moves (SF-SCHEMA-MOVES-1).
- The parts that it changes, as the table in design section 15 lists them:
  the settings file, the registry, the module copy, the coordinator
  workflow (SF-ACTIONS-WORKFLOW-UPDATE-1), the agent definitions and rule
  files that the factory wrote, the scripts of the work types, and the pin
  last. An unchanged file gets the new text. A file that the owner changed
  is never written over by a rule: the plan names it for the agent.
- The coordinator opens one update job from the owner's "Update" answer
  (SF-FACTORY-VERSION-QUESTION-1). How the job ticket gets its item file is
  decided here, in `docs/design.md` first. The job uses the states of the
  step table that every job uses.
- A rule, not a model, compares the pin in the pull request with the
  version of the owner's answer, and `factoryCommit` with the commit of
  that version's tag. This item decides where the rule runs. If it is a
  refusal of the guard, it gets its own test, mutation check and branch
  scan (CLAUDE.md hard rule 12).
- After the merge, Your actions lists each "After the update" step of the
  change log.
- The bootstrap writes the pin in its first pull request, so that a new
  target is never without one. Design section 15 names the one exception
  to "a new release does not approve itself": the first update job of a
  target of the cloud scheduled task that has no pin.

## What it must prove

- The design change in `docs/design.md` first, for each thing that design
  section 15 leaves to this item.
- Pester tests of the update command for each part of the table: an
  unchanged older file is updated; a file that the owner changed is not
  written over, and the plan names it. A mutation check for each.
- A Pester test: the plan-only mode writes no file, and the count of writes
  is exactly 0.
- A Pester test: a changed file that a reader of the new release refuses
  stops the command, and no pin is written.
- A Pester test: a new required setting with no rule for its value gives a
  wait for the owner, never a value.
- A Pester test of the pin rule: another version, and another commit, each
  send the job to the owner. A mutation check for each.
- A kill-resume test: the command stops after each part and runs again, and
  the checkout ends in the same one state.
- A Pester test: a second update job for one target is not opened while one
  is open.
- A run in `factory-sandbox` or `factory-sandbox-new`, with two factory
  releases:
  - the update job goes from the owner's answer to the merge, with the
    security pass, and the guard of the older release decides the merge;
  - the next coordinator run runs the newer release;
  - a job that was open during the update goes on;
  - the owner's merge command on the PC needs no step for the update
    (SF-PC-PINNED-RELEASE-1), or the run names the step that it needed;
  - a revert pull request of the update takes back the files and the pin,
    and the next run runs the older release (design section 15, The way
    back).
- This item touches `.github/` templates and code that writes to GitHub, so
  it gets the security pass (AGENTS.md section 5).

## Added 2026-12-04 (SF-AGENT-INSTALL-1)

Design section 16 and `docs/agent-guide.md` have the task "Update to the
newest release". Today that task runs the install tool again. When this
item builds the update command and the update job, it also changes that
task of the guide, the update prompt in the README and the user guide, and
the test of the prompts: the prompt then names the tool that shows the
plan of the update.
