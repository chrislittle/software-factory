# SF-SECURITY-REVIEW-1: an independent review of the whole design and every flow for security and good engineering practice

**OPEN.** Filed 2026-11-29 at the owner's request. Kind: review and code.

> **Open board** | Open work | 71 | **SF-SECURITY-REVIEW-1** | **Nobody has reviewed the whole factory for security and engineering practice as one system** |

## What it is

The owner asked, on 2026-11-29: when the guard proof (SF-COORDINATOR-GUARD-1),
the identities for each role (SF-VERDICT-SOURCE-1) and routing (SF-ROUTE-1)
are merged, the build session reviews the whole design and every flow, so
that the factory follows good security practice and good engineering
practice. The owner is not a programmer, so the result must be explained in
plain words.

A separate reviewer that built none of the factory does the review. It looks
at the factory as one system:

- Security: each identity and what it can do (least privilege), separation of
  duties between the builder, the reviewers, the coordinator and the merger,
  each key and token and where it lives, what a stranger, a fork pull request,
  an edited issue or a misbehaving model can do, the guard and the merge path,
  the local control panel, the workflows and their tokens, the supply chain
  (pinned actions, the pinned PowerShell, the module copy in a target).
- Engineering practice: tests and mutation checks, review and the security
  pass, failure handling and Not known, how a change is made and released,
  how easy the factory is to read, keep and change.
- The delivery choice (added by SF-ARCHITECTURE-DOC-1, at the request of
  the session that coordinates the work): a PowerShell 7 module and a page on
  127.0.0.1, against other ways to deliver the factory as an app. The
  known trade-offs are in `docs/architecture.md`, section 6: PowerShell 7 and
  `gh` must be installed first, each command starts from a command line, and
  there is no signed installer yet.

Each finding is fixed and tested, or filed as its own item. A design change
goes into docs/design.md first.

## What it must prove

- The review report, with each finding and what happened to it.
- Each fix with its test and mutation check.
- A plain-words summary for the owner: what is safe, what is not yet, and
  what each open risk means for the factory.
- A recommendation on the delivery choice, with the options and their
  costs, for the owner to decide.
