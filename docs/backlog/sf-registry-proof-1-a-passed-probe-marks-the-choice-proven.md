# SF-REGISTRY-PROOF-1: a passed probe marks its choice proven in the registry

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 41 | **SF-REGISTRY-PROOF-1** | **A work type shows as proven or to prove only because someone typed it, not because a probe passed** |

## What it is

Each registry entry has `proof`: `proven` or `to-prove` (SF-REGISTRY-1,
design section 3a). Routing and the bootstrap's role check skip a `to-prove`
entry unless the owner accepts it. Today a person writes the value by hand.
Nothing links it to the probe of section 10 that measured the choice, so an
entry can say `proven` with no probe behind it.

The sample registry marks a choice `proven` only when the factory already
works with it (the Claude Code builder and reviewers on the PC, Claude
Security), and marks every choice with a probe still to run as `to-prove`.
Version 1's first choices that wait for a probe (the routines coordinator,
the routine and Claude API deciders, the Copilot coding agent) are on with
`ownerAcceptsUnproven`.

The fix: each probe item writes a probe record in the repository, and
`proven` is set from that record. The app shows the probe and its date.

## What it must prove

- A test: an entry that says `proven` with no probe record is read as
  `to-prove`, or the reader refuses it by name.
- A test: a passed probe record changes the entry to `proven`.
- The app shows which probe proved each choice.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 11 (should fix): the catalogue says things that are not true. `routine-decider` and `claude-api-decider` are on (catalogue lines 354-391), but design lines 1997-2003 say such an answer counts for nothing; the two Claude reviewers say proven (catalogue lines 168, 194) and no run is recorded; a Copilot-only owner is told to make a Claude Code Desktop task (`PcWorkerStart.ps1:498`).

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

Part of finding 11 is fixed in the catalogue: `routine-decider` and
`claude-api-decider` are off, and the Claude reviewer and the Claude
security reviewer on the PC are to prove. A test holds one rule: no
catalogue entry that gets a start record says proven while the module has
no template of one of its scripts. The link from a probe record to
`proven` is still this item.
