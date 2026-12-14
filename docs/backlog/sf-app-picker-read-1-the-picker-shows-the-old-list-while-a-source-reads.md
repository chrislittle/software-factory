# SF-APP-PICKER-READ-1: the repository picker shows the old list while a new source reads

**OPEN.** Filed 2026-12-14 by SF-APP-FIRST-LOAD-1. Kind: code.

> **Open board** | Open work | 125 | **SF-APP-PICKER-READ-1** | **The repository picker shows the old list, and Apply uses the old source, while a new source reads** |

## What is wrong

Found while SF-APP-FIRST-LOAD-1 traced the reads of the page. In the
repository picker, the owner selects another source (for example Start-SfApp
on this PC). `onChange` in `src/app/index.html` then waits for the read of
that source. The read of Start-SfApp can take up to 2 minutes.

While the read runs:

- The picker shows the new source as selected, and the list of the old
  source. It does not say that the app reads.
- `ui.pending.source` is still the old source. Apply then shows a
  repository of the old source, while the picker showed the new one.

## What it must prove

- A node test selects a source whose read does not end. The picker says
  what the app reads, and it shows no list of the old source.
- Apply while the read runs does not show a repository of the old source.
- When the read ends Not known, the picker shows Not known with why.
- A mutation check for each of the three.
