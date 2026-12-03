# SF-CLAUDE-NEW-FEATURES-1: the design checks whether /ship, /code-review and Claude Approvals can fill parts of the Claude path

**OPEN.** Filed 2026-12-03 from an owner question. Kind: research, then design.

> **Open board** | Open work | 3 | **SF-CLAUDE-NEW-FEATURES-1** | **Claude now has /ship, /code-review and Claude Approvals, and the factory does not say whether they can fill parts of the Claude path** |

## What it is

The owner asked on 2026-12-03: "aren't there new features to help us such
as claude ship, claude code review & claude approvals that could slot into
the claude path?"

What is known, from the skill descriptions in the owner's Claude Code on
2026-12-03 (Claude's documentation pages are not read yet, so each fact
below is not verified until they are):
- `/ship` commits and pushes, opens a pull request, reviews it, fixes real
  problems, and watches it until it is merged or closed. It is told never to
  merge. Only a line the user types starts it.
- `/code-review` reviews a diff, a branch or a pull request at a chosen
  effort. Its `ultra` level runs a multi-agent review in the cloud. It can
  post findings as pull request comments.
- Claude Approvals is a policy file (`.claude/approvals.yml`) with custom
  classifiers (`.claude/classifiers/`), used with the Claude GitHub App. Its
  description warns that edits can let changes merge unreviewed.

Each could fill a part that the factory builds itself today: the builder's
push and pull request, the reviewer and security reviewer at the seam, or a
merge rule. The factory's rules still hold: a merge is decided by the
guard's tested rules (hard rule 12), never a model.

## What it must prove

- For each feature: Claude's documentation page, read with its date; what
  it does; how it starts (a typed line only, or also a trigger); its plan
  and cost; where it runs; and what it writes on GitHub.
- For each feature: a decision in docs/design.md. It fills a role (and
  which), it feeds a proof the guard reads, or it does not fit, with the
  reason.
- Claude Approvals: whether its policy can stand beside the guard, or can
  only weaken it. A rule that lets a change merge without the guard's proof
  is refused.
- A work-type entry and a sandbox probe item for each feature that fits.
- The like-for-like table of SF-TOOL-PARITY-1 has each feature that fits,
  with its GitHub Copilot match.
