# SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1: a label of the GitHub Actions coordinator starts no Copilot start workflow

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: design, then code or a probe.

> **Open board** | Stage 1: pieces | 62 | **SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1** | **With the GitHub Actions coordinator, the start label of the Copilot cloud agent starts no workflow run** |

## What is wrong

The factory workflow `factory-copilot-start.yml` runs on the label event of
`start:copilot-cloud-agent` (design section 7, How the Copilot cloud agent
starts). The GitHub Actions coordinator writes its labels with
`GITHUB_TOKEN`. GitHub's page says that "events triggered by the
`GITHUB_TOKEN` will not create a new workflow run", with some exceptions
(https://docs.github.com/en/actions/concepts/security/github_token, read
2026-12-14; design section 7, The identity of a builder on a runner). So
with that coordinator, the label starts no run, and the Copilot cloud agent
never starts. With the cloud scheduled task coordinator, the label carries
the owner's account, and the event starts the run (not measured for this
workflow; SF-COPILOT-AGENT-START-TOKEN-PROBE-1).

This is the default coordinator of an owner with only GitHub Copilot
(design section 3a). So, until this item is done, no job of that owner gets
a builder.

## A candidate way (from review round 1 of SF-COPILOT-AGENT-START-NO-PC-1)

The coordinator sends `workflow_dispatch` to `factory-copilot-start.yml`,
with the issue number as an input. Design section 14.5 says that an event
made with `GITHUB_TOKEN` starts no new run, except `workflow_dispatch` and
`repository_dispatch`
(https://docs.github.com/en/actions/concepts/security/github_token). Design
section 5 says that the dispatch of a workflow needs Actions, write, and that
the coordinator workflow has `actions: read` only; whether that lets it send
a dispatch is not verified (SF-TEST-RECORD-WORKFLOW-1). So this way needs
`actions: write` for the coordinator, or a probe. Not verified. A
`workflow_dispatch` run takes the branch that the caller chooses (design
section 14.5), so the workflow needs the same default-branch condition as
the coordinator workflow.

## What it must prove

- A way for the GitHub Actions coordinator: for example a
  `workflow_dispatch` or `repository_dispatch` from the coordinator, if the
  page lists it as an exception, or the coordinator workflow that runs the
  start itself. Each fact from a page with its date, or a sandbox run.
- A test that the coordinator of each host gives the start an event that
  runs the workflow, and a mutation check.
- Until then, the design and Your actions say that the Copilot start needs
  the cloud scheduled task coordinator.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Note from SF-FIRST-RUN-LIST-1 (2026-12-16)

The first end-to-end run uses the Claude work types only
(SF-FIRST-RUN-LIST-1). So the first run does not need this item. The first
run of the Copilot work types on the GitHub Actions coordinator needs it.
