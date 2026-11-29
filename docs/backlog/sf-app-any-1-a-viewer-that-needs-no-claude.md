# SF-APP-ANY-1: an owner with no Claude can watch the factory and act on it

**OPEN.** Filed 2026-11-29 by SF-WORDS-1. Kind: design and code.

> **Open board** | Open work | 20 | **SF-APP-ANY-1** | **The app needs Claude, so an owner with only GitHub Copilot has no control panel** |

## What it is

Design rule 10 and section 3a. Every role of the factory has a choice that
needs no Claude, except the app. In version 1 the app is a Claude desktop
artifact (design section 11). The factory runs the same without it (design
rule 1), but an owner with only GitHub Copilot then acts on GitHub directly:
labels, comments and pull requests, with no Live view, no Your actions and no
Versions screen.

This item finds a viewer that needs no Claude, and builds it from the same
code as the app. The app's GitHub reads and writes live in
`src/app/external/` (CLAUDE.md hard rule 2), so a second place to show the
same page needs no new GitHub calls. Where it runs (a static page the owner
opens, a page that GitHub serves, or another host) is for this item to decide,
in `docs/design.md` first. The owner decides any spend it needs.

It needs SF-APP-1 first.

**Decided 2026-11-29 from SF-ARCH-REVIEW-1** (`docs/design.md` section
14.6; the owner can reverse it): the viewer is the page that `Start-SfApp`
serves on 127.0.0.1 from the factory's PowerShell Gallery module. `gh` holds
the owner's sign-in, and the page gets no token. The local app server's
branch builds it and writes its design subsection.

**SF-APP-LOCAL-1 (2026-11-29) built its first slice.** `Start-SfApp` serves
the app on 127.0.0.1 from the owner's PC (design section 11, The local
server). It shows the Live view from a fresh read, and it can pause the
factory and remove the pause. What is left here: approve, decide and send
back, the coordinator's answer to them in `factory-sandbox`, and the words of
design section 3a.

## What it must prove

- `docs/design.md` sections 3a and 11 name the viewer, where it runs, and how
  it signs in to GitHub, with a source for each GitHub fact (hard rule 14).
- The viewer shows the same Live view, Your actions and Versions screen as the
  app, from the same code: one node test suite runs against both.
- An owner action written from the viewer (approve, pause, send back) reaches
  GitHub the same way as from the app, and the coordinator acts on it: proven
  in `factory-sandbox` with no Claude tool signed in.
- No token or secret is stored in the page or the repository (AGENTS.md
  section 8).
