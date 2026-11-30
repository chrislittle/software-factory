# SF-BUILDER-SOURCE-1: a builder's end record counts from an owner's login, not from a builder source

**OPEN.** Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code and schema.

> **Open board** | Open work | 91 | **SF-BUILDER-SOURCE-1** | **Any GitHub App that acts with an owner's login can end a builder, and a Copilot cloud agent's own end record does not count** |

## What it is

SF-STEP-INPUT-1 reads the state of a builder from its end record (design
section 4 and section 5, How the coordinator reads a job). The settings file
has trusted sources for the coordinator, the reviewer, the security reviewer
and the layer-2 scan record, but none for a builder. So a builder's end
record counts when its login is in `owners`, with or without a GitHub App.

What happens:

- A PC builder posts with `gh` as the owner: measured 2026-11-29 in
  `factory-sandbox-new` (issue 6), the comment has the owner's login and
  `performed_via_github_app` null. It counts.
- A cloud scheduled task (formerly routine) posts with the owner's login and the GitHub App
  `claude` (design section 5). It counts, and so does any other GitHub App
  that the owner let act with the owner's login. A wrong end record starts
  the reviewer early on a branch the builder did not finish. It cannot merge:
  the guard still needs a trusted SHIP and a passed `CI result` on the head.
- A Copilot cloud agent posts with its own account, which is not an owner.
  Its end record counts for nothing, and the builder reads as running.

Decide the builder's source: a `builder` kind of trusted source in the
settings file (a `target-settings` schema change, with its version bump and
an entry in `docs/schema-changes.md`), or the work type's own account in the
registry. Change `docs/design.md` first.

## What it must prove

- A test: an end record from the builder source counts, and one from an
  owner through another GitHub App does not.
- A test: a Copilot cloud agent's end record counts when its account is the
  builder source of its work type.
- The bootstrap writes the source for each builder it sets on.

Found again by SF-SECURITY-REVIEW-1 (SR-01), 2026-11-29: a PC builder posts as the owner with no GitHub App, the same source as the layer-2 scan record (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
