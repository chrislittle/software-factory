# SF-APP-CSP-INLINE-1: the control panel's Content-Security-Policy allows inline script, so escaping is the only wall

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (note in section 3 of the review). Kind: code.

> **Open board** | Open work | 100 | **SF-APP-CSP-INLINE-1** | **The control panel allows inline script, so one escaping slip in the page could run hostile text from GitHub** |

## What it is

The app server sends a Content-Security-Policy with
`script-src 'self' 'unsafe-inline'` and `style-src 'unsafe-inline'`
(`src/SoftwareFactory/Private/app/AppServer.ps1`). The page is one HTML
file with its script inside it (`src/app/index.html`). So the page's own
escaping is the only wall between text from GitHub (issue titles, comments)
and script.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
section 3) fuzzed 4032 hostile values and found every one escaped. It calls
this a note, not a finding today, and asks to move the script to a file and
drop `'unsafe-inline'` before the page gets more owner actions.

The page is also a Claude artifact (design section 11). The change must
keep that home working, or say in `docs/design.md` what changes for it.

## What it must prove

- The policy has no `'unsafe-inline'` in `script-src`, with a Pester test of
  the header.
- The app's node tests and the snapshot and demo modes still pass with the
  script in its own file.
- A mutation check: the header with `'unsafe-inline'` again fails the test.
- A measurement in a real browser that the page runs under the new policy.
