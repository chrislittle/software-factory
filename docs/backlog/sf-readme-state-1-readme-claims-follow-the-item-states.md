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
