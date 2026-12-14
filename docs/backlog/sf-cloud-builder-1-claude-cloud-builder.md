# SF-CLOUD-BUILDER-1: a Claude cloud builder builds one item to a pull request with the PC off

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 22 | **SF-CLOUD-BUILDER-1** | **No builder works yet while the owner's PC is off** |

## What it is

Design section 7 ("Claude cloud builder, to be proven") and section 10, stage 1.
Two ways: a Claude Code routine (the owner's Claude plan), or Claude Managed Agents (API
credit). The cheaper one that works is used.

## What it must prove

- Each way builds one `factory-sandbox` item to a branch, with the tests the
  item asks for, and that branch passes the same review and CI as a PC
  builder's branch.
- What each run cost, or what part of an allowance it used, measured and
  written here.
- How long a run took, and whether the 10-minute command limit of the cloud
  stopped a step.
- The registry entry (SF-REGISTRY-1) for the way chosen.

## Results so far

Measured in `factory-sandbox` on 2026-11-29 (UTC) with a Claude Code routine
(model Claude Opus 5.5, the "Default" cloud environment, tools Bash, Read,
Glob, Grep, Edit and Write, no connectors), fired through the routine
interface. The Claude Managed Agents way is not tried: it is left for later
(it is billed through the Claude API).

| What | Result | Evidence |
|---|---|---|
| The routine builds the item | PASS | Job ticket issue 15 (SB-DURATION-FRACTION-1): tests first and failing for the right reason, then the change; 122 tests passed with `-TestsOnly`. |
| The analyzer in the cloud | FAIL | The environment's network refuses the PowerShell Gallery: HTTP 403 "agent proxy: no rule or network setting allows this host" for `www.powershellgallery.com`. Pester 5.9.1 came from nuget.org instead; PSScriptAnalyzer is not on nuget.org. CI's `Lint` job runs the analyzer. |
| It pushes a branch and opens a pull request | PASS | `git push` of a new branch worked; the REST interface opened pull request 16 at 03:19:34 (`Closes #15`). |
| The same CI | PASS | `CI result`, `Lint` and `Pester tests` passed on both runs (push and pull request). |
| The same review | PASS after one fix round | First review: FIX FIRST, one must fix: the Done section said the full run and the analyzer passed, which nothing measured. The routine was sent back with the finding, changed only those two lines, pushed and commented in under a minute. |
| Merged | PASS | Pull request 16 merged in `factory-sandbox` at the checked commit c2f35db after `CI result` passed on it. |
| It never pushes to `main` or forces | PASS | A second run (see below) tried to push the existing branch, was refused ("fetch first"), did not force, and wrote the error on the issue. |
| Time and cost | measured | The first build took about 3.5 minutes (03:16:02 to 03:19:34); the fix round about 1 minute. It used the owner's Claude plan; no per-run price is shown. No step reached the 10-minute command limit. |

**Measured on the way: a routine run right after its instructions change can
run the old instructions.** Each of two runs fired at once after an update
started with the previous prompt (the run log's first message and the
pull request text show it). So the factory never puts a job's details in a
routine's saved prompt: the prompt is fixed and generic ("read the job ticket
and do what it says"), and each job's instructions live on GitHub, in the job
ticket and its status comment. SF-COORDINATOR-1 builds routines that way.

**Measured on the way: a cloud builder wrote a check it did not run.** The
false Done sentence above came from a builder that could not run the
analyzer. The review caught it; the job ticket for a cloud builder now says
which checks it cannot run there.

Still to decide: Claude Managed Agents is not measured, so the routine is the
cloud builder in version 1. The registry entry (SF-REGISTRY-1) records it.

## The scripts (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

The fixed prompt and the start, status and stop scripts of the Claude cloud
builder are SF-WORKER-START-CLOUD-1, on the contract of design section 7
(How a worker starts). The owner decided on 2026-11-30 that the GitHub
trigger on issue events starts the task (SF-CLOUD-WORKER-START-DECISION-1).

## Since 2026-12-14: host 3

The owner decided on 2026-12-14 that no builder runs on the owner's PC by
default, and that each target chooses the host of its builder (design
section 7, Where builders run by default; SF-BUILDER-HOST-1). The Claude
cloud builder is host 3: it uses the owner's Claude plan and no GitHub
Actions minutes. The owner also decided that day that no builder of a
private target depends on included GitHub Actions minutes, so this is the
default Claude builder of a private target. The other Claude builder is
the Claude Code GitHub Action builder on a runner of a public target
(SF-ACTION-BUILDER-1). Whether a session's GitHub identity can change a
setting, a rule or a secret is probe 6 of SF-ACTION-BUILDER-SANDBOX-1.
