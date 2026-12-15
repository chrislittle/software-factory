# SF-COPILOT-AGENT-START-PRIVATE-MINUTES-1: the Copilot start workflow uses included GitHub Actions minutes on a private target

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: design, then the owner's decision.

> **Open board** | Stage 1: pieces | 27 | **SF-COPILOT-AGENT-START-PRIVATE-MINUTES-1** | **On a private target, each start of the Copilot cloud agent uses included GitHub Actions minutes, which the owner ruled out** |

## What is wrong

The workflow `factory-copilot-start.yml` runs on `ubuntu-latest`. The owner
decided on 2026-12-14 that a private target never depends on included
GitHub Actions minutes (design section 7, Where builders run by default).
In a private repository, a run on a GitHub-hosted runner uses those minutes
(https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-12-14). Each start is one short run.

The builder-only pool of host 2 is the other runner of a private target.
The workflow holds the owner's token, and the pool runs code of a builder,
so the token must not go to that pool without a design.

## What it must prove

- The minutes that one start uses, measured in the sandbox.
- A choice for a private target, with the costs, as a question to the owner
  with a recommendation: the minutes of one short run for each start, or
  another runner. The answer goes into design section 12.
- Then the template and the bootstrap follow the choice, with tests.
