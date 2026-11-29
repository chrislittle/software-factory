# SF-APP-LOCAL-1: the owner opens the app from his own PC, with no Claude account

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: design and code.

> **Open board** | Open work | 19 | **SF-APP-LOCAL-1** | **The app needs a Claude account, so an owner without one has no control panel** |

## What it is

The app is a Claude artifact (design section 11). An owner with no Claude
account has no app. The owner's limits for a second home:

- Security comes first.
- The app is never on a public web page.
- It needs no Azure.
- It works for an owner with only Claude and an owner with only GitHub
  Copilot.
- One simple way to install it is best.

The decided direction (SF-ARCH-REVIEW-1, question 9): the SoftwareFactory
module gets `Start-SfApp`, which serves `src/app` on 127.0.0.1 only. `gh`
holds the owner's GitHub sign-in, and the page never gets a token.

This item is the first slice of SF-APP-ANY-1 (a viewer that needs no Claude):
the Live view from a fresh read, and the pause. SF-APP-ANY-1 stays open for
the other owner actions (approve, decide, send back) and the coordinator's
answer to them.

## What it must prove

- `docs/design.md` section 11 has the server's rules, before the code.
- Pester tests drive the request check, the path map and the action map with
  no external call, and each rule has a mutation check.
- node tests drive the page's new data source: it reads `/api/snapshot` when
  `Start-SfApp` serves the page, it reads the snapshot file otherwise, and a
  failed read is Not known.
- A live run on a PC against `factory-sandbox`: a request with no token gets
  HTTP 403, a wrong Host gets HTTP 403, a path outside the fixed list is
  refused, the snapshot loads, and after the stop the port is closed and no
  process remains.
