# SF-APP-SEARCH-NOT-KNOWN-1: the search says that nothing matches when the read of the job tickets failed

**DONE 2026-12-24.** PR: fix/sf-app-search-not-known-1-search-shows-not-known. Filed 2026-12-14 by SF-APP-FIRST-LOAD-1 (the review round). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-SEARCH-NOT-KNOWN-1** | 2026-12-24. **The search shows what it found, and says Not known with why for each read that failed** |

## What is wrong

Found while SF-APP-FIRST-LOAD-1 traced the listeners of the page. When the
read of the job tickets failed, the board is not known. `searchJobs` in
`src/app/index.html` then gives an empty list, and `searchHTML` says: No job
ticket or pull request matches "<text>". That is an answer from no data. It
must be Not known (CLAUDE.md hard rule 13).

SF-APP-FIRST-LOAD-1 fixed the same case while the first read runs: the
search then says that the app reads the job tickets.

## What it must prove

- A node test paints the search after a failed read. It says Not known with
  why, and it does not say that nothing matches.
- After a read that worked and found no match, the search still says that
  nothing matches.
- A mutation check for each case.

## Done (2026-12-24)

What changed, in `src/app/index.html`:

- `searchFacts` gives the search what it knows beside its job rows: why the
  job tickets or the pull requests are Not known, and how many job tickets
  have an item that is Not known. `searchHTML` shows it.
- A read that failed shows as "Job tickets: Not known" or "Pull requests: Not
  known", with why. When nothing was read, one box names both.
- When only the read of the job tickets failed, the search shows the pull
  requests whose number matches, with the link that Repository also shows.
- When only the read of the pull requests failed, the search shows the job
  tickets that match. It says "No job ticket matches" when there is none.
- The search counts the job tickets whose status was not read or is not
  there: their item cannot be found.
- After reads that worked, the search says that nothing matches. The sentence
  now says "no pull request of a job ticket", because the snapshot holds no
  other pull request.
- When the page stops with an error before it shows a read, the search said
  for ever that the app reads the job tickets. It now says Not known with why.
- A sibling of the same kind, fixed here: History said "None" for the pull
  request and the merge time when the read of the pull requests failed. It
  now says Not known.
- `docs/design.md` section 11 (The first view) says the rule.

A read that was cut short: the page cannot tell. The snapshot has only "ok" or
"failed" for a read. A failed page of a list makes the read "failed".

Tests: 10 new node tests in `tests/js/app-first-load.test.js`. Nine of them
start the page, and the search tests type in its search. `tests/js/app-words.test.js`
reads the new sentences. The search was also looked at in Chromium: no match,
a match, each failed read, both failed at 420 pixels wide, and the demo.

Mutation checks: 25 applied, 25 caught. They cover each fact of `searchFacts`,
each sentence, the limit of 8, the text of a title, the demo link, the page
that stopped, both History cells and the reason on Repository. The reason on
Repository survived first; it has a test now.

New items: SF-APP-FILTER-NOT-KNOWN-1, SF-APP-ACTIVITY-NOT-KNOWN-1,
SF-APP-ITEM-WORDS-1 and SF-APP-PULLS-HEADING-1.

Full suite: 7457 passed, 0 failed, 3 skipped; the node tests: 11 files passed.

## Review findings (2026-12-24)

- MUST FIX: "No pull request has <text> in its number." could be false. The
  snapshot leaves out a pull request whose text does not say
  `Closes #<issue>`. Fixed: the sentence names only a pull request whose text
  says that. The other sentences of the search name the job tickets, or a pull
  request of a job ticket, and the read holds all of those that the factory
  links with `Closes #<issue>`.
- MUST FIX: the test of the search while the first read runs looked for the
  old sentence, so it could not fail. Fixed: it uses `NO_MATCH`, and the test
  of the reads that worked proves that `NO_MATCH` finds the present sentence.
  No other negative assertion in `tests/` names words that this item changed.
- The new kind is in the review-traps skill: a reworded sentence leaves a
  negative assertion that cannot fail.

Mutation checks of the review round: 4 applied, 4 caught. The reading branch
prints the new sentence; the pull request sentence has no limit; that sentence
shows after both reads failed; the job ticket sentence also names pull
requests after their read failed.
