# SF-CLAUDE-NEW-FEATURES-1: the design checks whether /ship, /code-review and Claude Approvals can fill parts of the Claude path

**DONE 2026-12-04.** PR: docs/sf-claude-new-features-1. Filed 2026-12-03 from an owner question. Kind: research, then design.

> **Open board** | Closed since this list was last checked | 1 | **SF-CLAUDE-NEW-FEATURES-1** | 2026-12-04. **The design now says which new Claude features fit a role: two kinds of Claude code review can be a reviewer after a probe, and /ship, PR Steward and Claude Approvals fit no role** |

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

## Done (2026-12-04)

A change to documents only: no code, no schema, no catalogue entry and no
sample changed.

**What was read.** Claude's documentation, all on 2026-12-04, under
https://code.claude.com/docs/en/: `claude-ship`, `ship-command`,
`ship-command-troubleshooting`, `code-review`, `code-review-local`,
`code-review-pull-requests`, `code-review-costs`, `ultrareview`,
`pr-steward`, `pr-steward-setup`, `pr-steward-security`, `approvals`,
`approvals-setup`, `approvals-policy`, `approvals-classifiers`,
`approvals-github-rules`, `claude-code-on-the-web`, `github-actions` and
`commands`. No page on docs.claude.com was needed: the index of
code.claude.com lists every page of the three features. GitHub's
documentation, same date: "GitHub Copilot code review", "Review output
from Copilot" and "Getting pull requests ready to merge with Agent Merge".

**What changed.**

- `docs/design.md` section 3a has a new part, "New Claude features and the
  roles". It has one table of facts for six features (what each does, how
  it starts, its plan and cost, where it runs, what it writes on GitHub),
  a decision for each, the part "Claude Approvals and the guard", three
  other features that were read, and the GitHub Copilot match of each.
- `docs/design.md` section 12 has four new rows for the owner.
- SF-TOOL-PARITY-1 has a new part with each feature that fits and its
  GitHub Copilot match.

**The decisions.**

| Feature | Decision |
|---|---|
| `/ship` and `/steward` | No role. Only a typed line starts them, the watch lives in one session, and they act with the owner's sign-in. |
| `/code-review` | Reviewer on the PC, to prove. A `claude -p` run starts it with nothing pressed. |
| `/code-review ultra` (ultrareview) | Reviewer in Anthropic's cloud, paid, to prove and off. The `claude ultrareview` subcommand starts it from a script. |
| Code Review of Claude Ship | Reviewer in Anthropic's cloud, to prove. It can feed the review proof from its check run on the head commit. It needs a Team or Enterprise plan. |
| PR Steward | No role. It is a worker that the coordinator does not start. |
| Claude Approvals | No role and no proof. It can stand beside the guard only as one more refusal. A rule with `claude: approves`, with auto-merge or a merge queue, could only weaken the factory, and the design refuses it. |
| Auto-fix for pull requests | No role, for the reasons of `/ship` and PR Steward. |
| `/security-review` | Can be the security reviewer on the PC, to prove. |
| The Claude Code GitHub Action | Can be a reviewer on a GitHub-hosted runner, to prove. |

**Not verified** (each is in the design as not verified, and a probe item
measures it):

- Nothing was measured in the sandbox. Every fact is from a page.
- Which Claude plan the owner's organization has. Claude Ship needs Team or
  Enterprise.
- Whether Code Review of Claude Ship starts for a draft pull request that
  the factory opens, and whether a builder can write its check run through
  the same Claude GitHub App.
- The account that posts for `/code-review --comment`, the shape of the
  `--json` output of `claude ultrareview`, and whether a Team or Enterprise
  plan gets free ultrareview runs.
- Whether a `claude -p` run starts `/security-review`.
- Which GitHub read gives the auto-merge setting and the merge queue rule.
- The GitHub pages were read through a summary tool, so no sentence of
  theirs is quoted word for word except "Watch and fix".

**Tests.** None added: the change is documents only. Ledger, FactoryWords,
NoLiveIdentifiers and SourceHygiene passed, and the full suite passed
after the merge of `origin/main`.

**Mutation checks.** 0 applied, 0 caught: the change adds no rule in code
and no check.

**Found on the way.**

- The task named "the work-type parts of design section 9". In this
  design, section 9 is Releases and the settings file, and the work types
  are in section 7, which another open branch owns. So the new text is in
  section 3a, where the roles and their tools are, and in section 12.
- The design said nothing about GitHub auto-merge or the merge queue. A
  merge by either is a merge that the guard did not decide
  (SF-OUTSIDE-MERGE-CHECK-1).

**New items filed.**

- SF-CLAUDE-CODE-REVIEW-ENTRY-1: the catalogue entry for Code Review of
  Claude Ship.
- SF-CLAUDE-CODE-REVIEW-PROBE-1: its sandbox probe. It waits for the owner.
- SF-ULTRAREVIEW-ENTRY-1: the catalogue entry for ultrareview.
- SF-ULTRAREVIEW-PROBE-1: its sandbox probe. It waits for the owner.
- SF-REVIEW-COMMANDS-ENTRY-1: the catalogue entries for `/code-review` and
  `/security-review` on the PC.
- SF-REVIEW-COMMANDS-PROBE-1: their sandbox probe.
- SF-CLAUDE-ACTION-REVIEWER-1: the probe, then the entry, for the Claude
  Code GitHub Action as a reviewer. It waits for the owner.
- SF-OUTSIDE-MERGE-CHECK-1: the readiness check names auto-merge, a merge
  queue, a Claude Approvals policy that lets Claude approve, and PR
  Steward.
