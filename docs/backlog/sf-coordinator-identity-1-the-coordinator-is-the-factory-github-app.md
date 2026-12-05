# SF-COORDINATOR-IDENTITY-1: the coordinator acts as the factory's GitHub App, not as a person

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: design and code.

> **Open board** | Open work | 83 | **SF-COORDINATOR-IDENTITY-1** | **The coordinator and the reviewers write as one person, so a team cannot share the factory** |

## What it is

A routine writes with the owner's GitHub login and
`performed_via_github_app: claude` (measured, design section 5). So one
identity fills the coordinator, the reviewer and the security reviewer, and
the trust of the whole factory is tied to one person. SF-VERDICT-SOURCE-1
covers the reviewers' source; the coordinator branch files
SF-COORDINATOR-SOURCE-1 for the coordinator's source.

A team needs a coordinator identity that is not a person: the factory's
GitHub App (design section 5, Merging). The GitHub Actions host
(SF-ACTIONS-HOST-1) can use its installation token; the Azure Functions app
already plans to. This item says in `docs/design.md` which identity each
host uses, and how `trustedSources` names it.

## What it must prove

- `docs/design.md` sections 5 and 9 name the coordinator's identity for each
  host, with a source for each GitHub fact.
- In `factory-sandbox`, a coordinator comment made with the App's token
  carries the App, and the lock and the merge proof count it as the
  coordinator's, measured.
- A Pester test: a comment from the owner's own login no longer counts as
  the coordinator's when the settings name the App.

## Added 2026-12-05 (SF-MERGE-IDENTITY-BYPASS-1)

Design section 5, The merge identity: the coordinator's identity is never
the merge GitHub App. A cloud scheduled task is a model session, so it must
not hold a token that can merge past the guard.
