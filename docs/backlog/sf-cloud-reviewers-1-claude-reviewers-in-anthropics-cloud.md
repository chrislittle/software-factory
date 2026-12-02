# SF-CLOUD-REVIEWERS-1: the Claude reviewer and the Claude security reviewer also run in Anthropic's cloud

**OPEN.** Filed 2026-12-02 by SF-README-CLOUD-BUILDER-1. Kind: work types.

> **Open board** | Open work | 102 | **SF-CLOUD-REVIEWERS-1** | **With the PC off, a Claude job can be built in Anthropic's cloud but not reviewed, because both Claude reviewers run only on the PC** |

## What it is

The catalogue has a Claude cloud builder (`anthropic-cloud`), but the
Claude reviewer and the Claude security reviewer have only `pc` entries.
The owner wants the factory to run with nothing pressed (design section 12,
2026-11-30), and the PC is a choice, not a need. A target with its PC work
types off has no Claude review.

Each run of a cloud scheduled task is a Claude Code on the web session
(https://code.claude.com/docs/en/claude-code-on-the-web, read 2026-12-02).
A run waits when a permission prompt appears, until someone answers it
(https://code.claude.com/docs/en/routines, read 2026-12-02). A reviewer
prompt must not cause one.

## What it must prove

- Two catalogue entries, Claude cloud reviewer and Claude cloud security
  reviewer, on `anthropic-cloud`, to prove, with samples and tests.
- Each starts by the same trigger as the Claude cloud builder
  (SF-WORKER-START-CLOUD-1), and reads the rules from the default branch
  (design section 5, SF-REVIEWER-RULES-CHECKOUT-1).
- A sandbox run: each writes its record line on the exact commit, with
  nothing pressed.
- The README picture and design section 9 name them.
