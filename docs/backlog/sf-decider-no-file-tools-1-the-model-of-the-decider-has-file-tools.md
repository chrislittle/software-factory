# SF-DECIDER-NO-FILE-TOOLS-1: the model of the decider still has file tools

**OPEN.** Filed 2026-12-28 by SF-DECIDER-WORKFLOW-1. Kind: design and probe.

> **Open board** | Stage 1: pieces | 73 | **SF-DECIDER-NO-FILE-TOOLS-1** | **The decider's model has the tools Read and Write; with no tool, text in a job ticket could make it do nothing at all** |

## What is wrong

The model of the decider reads one data file and writes one answer file
(design section 6). So it has the tools `Read` and `Write`, with a permission
rule for each file. The process of the model holds the Claude credential and
a `GITHUB_TOKEN` that only reads. That the rules keep the model from another
file is Claude Code's documentation, not a measurement
(SF-DECIDER-SANDBOX-1).

A model with no tool needs no such rule: the data goes in the prompt, and the
answer comes back as the output of the run.

## What it must prove

- The Claude Code documentation, with the date of the read, says how a run
  with no tool gives an answer in a fixed form, and which output of the
  Claude Code GitHub Action holds it.
- The design says how the data stays marked as data in the prompt, and which
  size the prompt can have.
- A sandbox run with no tool gives an answer that
  `New-SfDeciderAnswerComment` keeps as it is. The date, the run number and
  the spend are written here.
- Or this item says, with a source, why the two tools stay.
