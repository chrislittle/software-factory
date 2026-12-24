# SF-ARCH-PICTURE-CLOUD-WORKER-1: the architecture picture does not show the cloud worker start

**OPEN.** Filed 2026-12-04 by SF-DOCS-SWEEP-1. Kind: documents and pictures.

> **Open board** | Open work | 117 | **SF-ARCH-PICTURE-CLOUD-WORKER-1** | **The picture of where each part runs does not show the cloud worker task, so the owner sees no worker in Anthropic's cloud** |

## What is wrong

`docs/architecture.md` section 1 has one picture of where each part runs
(`docs/images/architecture/system-light.svg` and `system-dark.svg`). The
picture and its alt text show workers on the PC and the two GitHub Copilot
choices only. Since SF-WORKER-START-CLOUD-1 (pull requests 79 and 82), a
work type in Anthropic's cloud starts by its own cloud scheduled task: the
coordinator writes the start record, then the label `start:<kind>`, and
that label event starts the task. SF-DOCS-SWEEP-1 changed the text of the
document, not the picture.

## What it must prove

- The picture, in its light and its dark file, shows the cloud worker task
  in Anthropic's cloud, the label `start:<kind>` as its start, and its
  writes (one claim comment, the branch, the end record).
- The mark of the task says "built, not proven yet", as SF-FLOWS-1 has not
  run.
- The alt text in `docs/architecture.md` is the desc text of both files,
  word for word: `tests/unit/ReadmeQuickStart.Tests.ps1` passes.

## Note from SF-README-STATE-1 (2026-12-24)

The same picture says in its text for arrow 7 that no factory code starts the
GitHub Copilot cloud agent. SF-COPILOT-AGENT-START-NO-PC-1 built that start,
and it is not proven. The picture also shows no start of a worker on the PC,
which SF-WORKER-START-PC-1 built (`Invoke-SfPcWorkerRun`). The text of the
document says both. The picture must say both too.
