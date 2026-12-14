# SF-APP-FIRST-LOAD-1: the app says "Not known" while its first read of GitHub is still running

**DONE 2026-12-14.** PR: fix/sf-app-first-load-1. Filed 2026-12-10 by SF-PC-WORKER-SANDBOX-1 (the fifth run). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-FIRST-LOAD-1** | 2026-12-14. **The app says what it reads while its first read runs, and every read ends at a time limit with Not known** |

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

## Done (2026-12-14)

**What changed.**

- The page's static first view (`src/app/index.html`, the `main` element)
  no longer says "Not known". It says "The page starts", in a new box with
  no hatch and no colour (`.readbox`). The hatch stays for Not known only.
- `start()` paints the first view of its source before its first read:
  "Start-SfApp reads GitHub", "The app reads the snapshot file" or "The app
  reads the example data" (with the notice of the demo). The words are the
  table `FIRST_VIEW`, painted by `firstViewHTML`.
- The kind of the first source comes from one new function,
  `firstSourceKind` in `src/app/external/data.js`. `openFirstSource` reads
  by it, and the first view says it, so the two cannot disagree.
- Every read that the page fetches (the session, the server snapshot, the
  snapshot file) and the load of the demo script now ends at `READ_LIMIT`:
  130 seconds. At the limit, `withTimeLimit` stops the fetch (an
  AbortController) and the answer is Not known with why. A session answer
  that comes after the limit is not kept. Start-SfApp stops a request at
  120 seconds, so its own Not known answer comes first.
- `startPage()` runs `start()`. When `start()` stops with an error while
  the first view still shows, the page shows Not known with why, and the
  error goes to the browser console. A screen that was already painted
  stays.
- When a read fails, the page shows Not known with the read that failed,
  as before.
- `docs/design.md` section 11 has a new paragraph, The first view.

**Tests.** `tests/js/app-first-load.test.js` (17 tests) runs the page's own
`start()`, `startPage()` and `firstViewHTML`, and the real data.js readers,
with a stand-in clock. It proves the first view while the session read and
the snapshot read run, Not known after a failed read, a time-limit read
through the real data.js, an error before and after the first paint, each
reader at its limit, an answer in time with its timer cleared, and the
order of the page limit and Start-SfApp's limit (read from
`AppServer.ps1`). `tests/js/app-words.test.js` now reads the first views,
the stopped words and the time-limit reasons. The lift lists of
`app-data`, `app-demo` and `app-server` name the new helpers.

**Mutation checks: 19 applied, 19 caught.**

- M1 the static first view says Not known with the hatch.
- M2 `start()` paints no first view.
- M3 the first view in the hatch box.
- M4 the first view words say Not known.
- M5 `startPage` keeps the first view after an error.
- M6 `startPage` replaces a painted screen after an error.
- M7 the readbox styled with a dashed (hatch) border.
- M8 `withTimeLimit` has no limit.
- M9 the limit does not stop the fetch.
- M10 the server read at the limit gives the wrong reason.
- M11 the file read at the limit gives the wrong reason.
- M12 a late session answer is kept.
- M13 the session at the limit is a session.
- M14 the demo script load has no limit.
- M15 `firstSourceKind` forgets the demo.
- M16 the page limit is below Start-SfApp's limit.
- M17 `openFirstSource` does not read by `firstSourceKind`.
- M18 the timer is not cleared after a read in time.
- M19 the demo first view gets the words of the snapshot file.

Each mutation made a test fail by its own check. M8 and M14 fail by
assertion, not by a hang: the stand-in read answers well 30 ms after the
stand-in limit.

**Found on the way, filed as new items.**

- SF-APP-ACTION-LIMIT-1: the owner action (the pause) is a write and has no
  time limit in the page yet.
- SF-APP-PICKER-READ-1: the repository picker shows the old list, and
  Apply uses the old source, while a new source reads.

**Full suite.** `./tools/Invoke-SfTests.ps1` after `origin/main` was merged:
4733 Pester tests passed, 0 failed, 1 skipped; 10 node test files passed.

## Review round 1 (2026-12-14)

The independent review said FIX FIRST. Each finding and what happened:

- **MUST FIX: a resize or a new fragment during the first read replaced the
  first view.** `start()` adds the resize and hashchange listeners before
  its first read, and both call `paint()`, which painted a page from empty
  state ("Not known", "Problems: 0"). Fixed: `ui.reading` is true from the
  first view until `showRepository` has the read, and `paint()` keeps the
  first view while it is true. A fragment that changes during the read sets
  the screen that the read then paints. Every other listener that `start()`
  adds before its first read was checked: Escape and Close only close parts,
  and click and change find no control on the first view. The search field
  was the one other path: typed text during the read said "No job ticket or
  pull request matches". Fixed: the search says "The app reads the job
  tickets now. The search works when the read ends."
- **Note: the server's 504 sentence.** `openServerSource` does not show the
  body of an answer that failed, so the owner reads "The answer was HTTP
  504." The comment in data.js and design section 11 now say that.
- **Note: the 10-second margin.** Start-SfApp answers one request at a time,
  so a request that waits behind another one can reach the page's limit
  first. The comment and design section 11 now say so. The page then shows
  `READ_LIMIT.server`, which is Not known too.
- **Note: the stopped words.** Now "before it showed what it read".
- Filed: SF-APP-SEARCH-NOT-KNOWN-1. After a failed read, the search still
  says that nothing matches. That was there before this branch.

**Tests.** A new test in `tests/js/app-first-load.test.js` fires the resize,
hashchange and input listeners that `start()` added while the read runs, then
ends the read. `app-words` reads the new search words.

**Mutation checks: 5 applied, 5 caught.** M20 `paint()` does not keep the
first view; M21 `start()` does not set `ui.reading`; M22 `showRepository`
does not clear it; M23 the search answers from empty state while it reads;
M24 `searchHTML` ignores the reading flag.

**Full suite after the round.** 4733 Pester tests passed, 0 failed, 1
skipped; 10 node test files passed.
