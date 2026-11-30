# SF-APP-DEMO-1: a newcomer can see the control panel with sample data and no target

**OPEN.** Filed 2026-11-29 by SF-README-REVIEW-1 at the owner's request. Kind: code.

> **Open board** | Open work | 94 | **SF-APP-DEMO-1** | **A newcomer cannot see the control panel before the factory is in a target repository** |

## What it is

`Start-SfApp` serves the control panel for one target repository. It reads
that target with `gh`. A newcomer who has no target yet, or who wants to
look before the bootstrap, cannot see the page at all.

A demo mode shows the page with the factory's own sample data
(`schemas/samples/`), reads no repository and writes nothing. The page says
clearly that the data is sample data, on every screen. No owner action
reaches GitHub in the demo mode.

README.md names this item under "Coming". Change that line when this item
closes. Change `docs/design.md` section 11 first.

## What it must prove

- A node test drives the page in the demo mode with the samples: every
  screen shows the sample-data notice, and no fetch leaves the page.
- A Pester test: the demo mode makes no call through the boundary, and an
  owner action in the demo mode reaches no write.
- A mutation check on each rule (the notice, the no-write rule).
