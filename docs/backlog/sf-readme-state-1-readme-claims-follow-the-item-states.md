# SF-README-STATE-1: a test fails when README.md calls an item open after it closed

**OPEN.** Filed 2026-11-29 by SF-README-REVIEW-1. Kind: code.

> **Open board** | Open work | 97 | **SF-README-STATE-1** | **README.md names open items as not done, and nothing fails when one of them closes** |

## What is wrong

README.md says many things are "not measured", "not proven" or "not built
yet", each with an item ID. When that item closes, the sentence becomes
wrong, and nothing fails. The README review of 2026-11-29 found such
sentences: the cloud scheduled task coordinator was "built, and not proven"
after SF-COORDINATOR-1 closed with live runs, and the repository was called
private after it went public.

`tests/unit/ReadmeQuickStart.Tests.ps1` already does this for one item: it
fails when README.md says the module is not on the PowerShell Gallery after
SF-GALLERY-PUBLISH-1 closed. The same rule can cover every item ID in a
sentence that says "not", "yet" or "to prove".

**Changed by SF-README-2 (2026-11-29).** README.md names no item ID in its
text any more. Each part that is not finished has a line that starts with
the link `[Coming](docs/backlog/<item file>)`. So the rule now reads those
links: a "Coming" link to a DONE item file is the stale sentence.
`tests/unit/ReadmeQuickStart.Tests.ps1` fails on a link to a file that does
not exist. It does not read the state of the item.

## What it must prove

- A Pester test reads each `[Coming](...)` link in README.md, finds its item
  file, and fails when that item is DONE.
- A planted README text with a "Coming" link to a DONE item fails the test,
  and a planted link to an OPEN item passes.
- A mutation check on the rule.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 12 (should fix): the documents are too large and behind `main`. The design has 81,806 words; `docs/architecture.md:136` says 10 cmdlets (18 are exported); lines 341-344 say schema versions 4, 2 and 4 (9, 3 and 5 are true); line 459 says `actions: read` (it is write); `README.md:314` and `docs/agent-guide.md:204` say settings version 4 (9 is true); design section 11 says the owner approves in the app (lines 5068-5070), and the app only pauses; the pictures date from 2026-11-29. Agents filed 155 items after 2026-12-02 and closed 37.
