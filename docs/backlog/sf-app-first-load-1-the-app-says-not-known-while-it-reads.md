# SF-APP-FIRST-LOAD-1: the app says "Not known" while its first read of GitHub is still running

**OPEN.** Filed 2026-12-10 by SF-PC-WORKER-SANDBOX-1 (the fifth run). Kind: code.

> **Open board** | Open work | 121 | **SF-APP-FIRST-LOAD-1** | **The app shows "Not known" for about 15 seconds while its first read of GitHub runs** |

## What is wrong

Measured in the fifth sandbox run (2026-12-10). The owner started the app
with `Start-SfApp -Repository <owner>/factory-sandbox`. For about 15 seconds
the page showed only "Not known. The app reads the snapshot." The owner
thought that the app was empty. Then it showed the jobs. The same read with
`tools/Export-SfAppSnapshot.ps1` took about 14 seconds for 18 job tickets.

"Not known" means that a read failed or could not run (CLAUDE.md hard rule
13). A read that still runs is not unknown. The page text is fixed in
`src/app/index.html`, in the `main` element.

## What it must prove

- While the first read runs, the page says that it reads GitHub, and it
  does not say "Not known".
- When the read fails, the page says "Not known" with the read that failed,
  as before.
- A node test lifts the page's first view and checks both cases, with a
  mutation check for each.
