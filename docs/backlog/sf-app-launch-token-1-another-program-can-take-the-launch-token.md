# SF-APP-LAUNCH-TOKEN-1: the control panel's launch token is in the browser's command line and on the console

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-10). Kind: code.

> **Open board** | Open work | 99 | **SF-APP-LAUNCH-TOKEN-1** | **Another program on the PC can read the launch token and take the control panel's session first** |

## What it is

`Start-SfApp` opens the browser with `Start-Process -FilePath $Url`, and the
address holds the launch token
(`src/SoftwareFactory/Private/external/AppServerListener.ps1`). With
`-NoBrowser` it writes the address to the console. The token works once, and
the page uses it at once.

On macOS and Linux other accounts can usually read the command line of a
process (the review's statement, not measured). A program that reads the
token first gets the session: it can read the snapshot and set or remove
the pause. The owner then sees only that the address was used.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-10) asks for: on a refused launch, the page says plainly that another
program took the session, and tells the owner to stop `Start-SfApp`. A
desktop shell with no port removes the token (review, section 4).

## What it must prove

- A node test of the page: a refused launch shows the plain sentence, in
  ASD-STE100, with the way to stop the server.
- A Pester test that the server writes nothing to the console that holds
  the session token.
- A mutation check of each.
