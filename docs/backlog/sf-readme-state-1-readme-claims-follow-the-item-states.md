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

## What it must prove

- A Pester test reads each item ID in README.md, finds its item file, and
  fails when a sentence that says the work is not done names a DONE item.
- A planted README text with a DONE item in a "not measured" sentence fails
  the test, and a planted OPEN item passes.
- A mutation check on the rule.
