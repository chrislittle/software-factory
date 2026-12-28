# SF-MERGE-WORKFLOW-COPY-1: a target with no GitHub Actions coordinator gets no merge workflow

**OPEN.** Filed 2026-12-15 by SF-MERGE-WORKFLOW-1. Kind: code.

> **Open board** | Stage 1: pieces | 109 | **SF-MERGE-WORKFLOW-COPY-1** | **A target whose coordinator is a cloud scheduled task gets no merge workflow, so it cannot merge after the merge identity ruleset** |

## What it is

The merge workflow `.github/workflows/factory-merge.yml` runs the merge
command from the module copy in `.factory/module/` on the default branch.
The bootstrap writes that copy only with the GitHub Actions coordinator
(design section 14.5). So SF-MERGE-WORKFLOW-1 writes the merge workflow only
when the GitHub Actions coordinator is on.

What happens now: a target whose coordinator is a cloud scheduled task gets
no merge workflow and no module copy. When the owner makes the ruleset of
docs/owner-actions.md action 14, part D, on such a target, GitHub refuses
the merge command (not measured), and no part can merge.

What to build: the bootstrap writes the module copy and the merge workflow
when the owner asks for the merge workflow, also with no GitHub Actions
coordinator. Or the readiness check says, for such a target, that part D
stops every merge.

## What it must prove

- A Pester test: the bootstrap plan of a target with the cloud scheduled
  task coordinator and the merge workflow asked for holds the module copy
  and `.github/workflows/factory-merge.yml`, with a mutation check.
- A Pester test: the same target gets `.github/workflows/factory-decider.yml`
  when it is public and the decider workflow is on (the note below), with a
  mutation check.
- Or a Pester test: the readiness check names the missing merge workflow
  when the merge identity ruleset is on, with a mutation check.

## Note from SF-DECIDER-WORKFLOW-1 (2026-12-28)

The decider workflow runs the same module copy. So a public target whose
coordinator is a cloud scheduled task gets no decider workflow either
(`Get-SfDeciderWorkflowPlan`), and Your actions says why. The copy that the
Copilot start workflow brings is enough for the decider workflow.
