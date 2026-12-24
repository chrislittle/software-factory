# SF-BUILDER-IDEAS-AGENSH-1: three ideas from a multi-agent harness, checked against the factory's builders

**OPEN.** Filed 2026-12-18 by the owner's request. Kind: design, then code if wanted.

> **Open board** | Open work | 143 | **SF-BUILDER-IDEAS-AGENSH-1** | **Three ideas from the Agensh multi-agent harness are not yet checked against the factory's builders: a key the worker never holds, a token budget, a separate tester** |

## What is wrong

The owner asked if the factory should adopt Agensh (the open source
multi-agent harness at github.com/microsoft/agensh) or is close to it. The
answer, on 2026-12-18, was no: Agensh runs many agents on one large task, on
its own Git server, chat server and database, on a Linux host with Docker.
The factory works one backlog on GitHub, and the guard decides each merge
from proof for the exact commit (CLAUDE.md hard rule 12).

Three of its ideas can make the factory's builders safer or cheaper. Nothing
checks them against the factory yet.

Source: the repository's README, core/README.md and REPRODUCE.md, read
2026-12-18 through the public web page. The GitHub CLI could not read the
repository: the organization enforces SAML single sign-on for tokens. The
facts below are as those pages state them. None is measured.

## The three ideas

1. **The worker never holds the model key.** In Agensh, a proxy outside the
   worker's container holds the gateway credential and adds it to each
   request. The worker's network reaches only that proxy, and an allow list
   limits where the proxy sends requests (REPRODUCE.md section 6,
   core/proxy/egress_filter.py). The question for the factory: which
   builders and reviewers hold a token or an API key in their own process
   today, and can each one use a key that it cannot read?
2. **A token budget per worker.** Agensh has a token_budget skill that stops
   a run at a set limit, off by default (REPRODUCE.md sections 3.4 and 3.5).
   The removed release notes check capped Copilot AI credits for each run
   (SF-CHANGELOG-WATCH-1). The question: does every builder host the factory starts
   have a cap that stops the run, and does the job then wait for the owner
   (CLAUDE.md hard rule 13), never retry in a loop?
3. **A tester that is not the builder.** Agensh can start independent tester
   agents beside the workers, which run a test suite (REPRODUCE.md sections
   3.4 and 3.5). The factory has a separate reviewer and CI. The question:
   does a separate tester add a proof that CI and the review do not give,
   for example tests written from the work item, not from the builder's code?

## What it must prove

- For each idea, a written answer in docs/design.md or in this item: the
  factory already does it (with the code or the measurement that shows it),
  it is not wanted (with the reason), or it is a new item with its own proof.
- For idea 1, a list of each builder and reviewer host with where its key
  lives. A host where the worker can read a key is a measured fact from the
  sandbox, or it is said as not verified.
- No change to how the guard decides a merge.
