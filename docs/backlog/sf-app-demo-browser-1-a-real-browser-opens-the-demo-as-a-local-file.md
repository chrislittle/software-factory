# SF-APP-DEMO-BROWSER-1: a test opens the demo as a local file in a real browser

**OPEN.** Filed 2026-11-29 by SF-APP-DEMO-1. Kind: code.

> **Open board** | Open work | 95 | **SF-APP-DEMO-BROWSER-1** | **No automated test opens the demo of the app as a local file in a real browser** |

## What it is

SF-APP-DEMO-1 made `src/app/demo.html`, which sends the browser to
`index.html?demo`. The page then loads `demo/demo-snapshot.js` and shows the
example data. The node tests drive the page's functions with a stand-in
document. They do not prove that a real browser loads the script as a local
file, follows the redirect, or paints the notice.

One manual run proved it on 2026-11-29: Microsoft Edge (headless) opened
`demo.html` as a local file and showed the demo. Nothing repeats that run on
a change, so a change that breaks the page as a local file passes CI.

## What it must prove

- A test opens `src/app/demo.html` as a local file in a headless browser on
  the CI runner and finds the notice "Demo: example data. Nothing here reads
  or writes GitHub." and the repository `contoso/example-app` on the page.
- The test fails when `demo/demo-snapshot.js` is missing (a mutation check).
- The test makes no request to the network: the run records no request
  outside `file://`.
- Which browser the GitHub-hosted runner has is not verified: the item reads
  the runner image documentation first and cites it.
