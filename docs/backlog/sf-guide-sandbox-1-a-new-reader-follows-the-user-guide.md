# SF-GUIDE-SANDBOX-1: a reader who did not build the factory follows the user guide in a sandbox

**OPEN.** Filed 2026-11-29 by SF-USER-GUIDE-1. Kind: probe.

> **Open board** | Open work | 97 | **SF-GUIDE-SANDBOX-1** | **Nobody who did not build the factory has followed the user guide in a sandbox repository yet** |

## What it is

SF-USER-GUIDE-1 wrote `docs/user-guide.md`. Its commands and links are
checked by `tests/unit/ReadmeQuickStart.Tests.ps1`, and its screenshots come
from the demo. A test cannot show that a new owner understands each step,
or that each daily task works end to end on a real target. SF-USER-GUIDE-1
asked for that run; a build session cannot do it.

## What it must prove

- A reader who did not build the factory follows the guide in
  `factory-sandbox`: opens the control panel, writes a backlog item, opens a
  job ticket by hand, does one line of Your actions, pauses the factory and
  removes the pause, and runs the merge command on one job.
- Each step that did not work as the guide says becomes a fix to the guide
  or its own item, and the result goes into the Done section.
