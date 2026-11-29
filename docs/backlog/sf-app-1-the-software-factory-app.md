# SF-APP-1: the Software Factory app reads GitHub and the coordinator health, and shows each job where it is

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 30 | **SF-APP-1** | **The app shows a snapshot file only; it does not read the sandbox live yet** |

## What it is

Design section 11 and design rule 1: the app is only the user interface. It
reads state, shows it, and writes the owner's actions to GitHub (approve,
decide, pause, set a version, send back). Nothing that moves a job runs in it,
and the factory runs the same with the app closed. An HTML artifact, plain
JavaScript, no build step; every `fetch` lives in `src/app/external/` (CLAUDE.md
hard rule 2).

This item is the first slice: the repository picker, the Live view (each job
where it is, the stages that wait for the owner, the side panel with Your
actions, Problems and Activity) and Connections (the health of the
coordinator and each sign-in). The other screens of section 11 get their own
items when this one lands.

## What it must prove

- node tests lift the app's own functions (`tests/js/_harness.js`) and drive
  them with real-shaped job status documents (schema `job-status`).
- A state that could not be read shows "Not known", never a guess (hard rule
  13).
- Every part that opens has Close or Cancel, and Escape (hard rule 10), tested.
- Pointed at `factory-sandbox`, it shows each job where GitHub says it is
  (section 10, stage 1, and stage 4).
- Every word on screen uses real terms only, and none of the rejected words
  (hard rule 9).

## Built so far (2026-11-29)

Branch `feat/sf-app-1-the-app`. The item stays OPEN until the app reads
`factory-sandbox` live (SF-APP-PROBE-1), the last line of "What it must
prove".

**What was built.**

- `src/app/index.html`: one page, plain JavaScript, no build step. The CSS
  holds light and dark colours, and one column under 860 pixels with no page
  scroll sideways. No test measures these: the coordinating session measures
  them in a browser and records the result here. The window title is
  "Software Factory · <repository>". Screens:
  - the repository picker (Cancel and Escape), with the source (snapshot
    file, or GitHub read by the app) and the repositories the source lists;
  - the Live view: one column for each state label, in the step table's
    order (To sort, Ready, Building, Review, CI, Merged, Stopped). A job with
    no state label or with two is in a Not known column, with why. A job
    with `factory:needs-owner` stays at its stage and is marked "Waits for
    the owner", and its column says how many wait. Each job shows its
    status reason, round, work type, review and CI result from the status
    comment, or "Not known" with why, and its pull requests with the CI
    result runs in words;
  - the side panel: Your actions (each job that waits for the owner, with
    the reason), Problems (each failed read, each refused document, each
    job whose state or status is Not known, each status that names another
    state than the label), Activity (status comment writes and merges);
  - Connections (Close and Escape): the snapshot's read time, each read
    with its time or "Not known" with the reason, and the coordinator's
    newest status comment write.
- `src/app/external/data.js`: the one data interface (`listRepositories`,
  `readRepository`). The snapshot source reads an app-snapshot document from
  a file beside the page or a file the owner opens. The live source answers
  "Not known" with "The app cannot read GitHub yet. SF-APP-PROBE-1 proves
  how." The app writes nothing.
- `schemas/app-snapshot.schema.json` v1 with its sample, and its entry in
  `docs/schema-changes.md`. `docs/design.md` section 11 says how the app
  reads.
- `tools/Export-SfAppSnapshot.ps1 -Repository <owner>/<name>`: reads the
  target with `gh api` (every page), and writes the snapshot. The pure part
  is `src/SoftwareFactory/Private/app/AppSnapshot.ps1`: the job tickets, the
  status comment from a coordinator account the settings file trusts (read
  with `ConvertFrom-SfStatusComment`), the pull requests that say "Closes
  #<issue>" for a job ticket, the CI result check runs on their head, and
  the settings file and registry through their own readers. The tool was not
  run against any repository.
- The product word list moved to `tests/fixtures/factory-words.json`;
  `tests/unit/FactoryWords.Tests.ps1` and the app's words gate read it.

**Tests.**

- `tests/js/app.test.js` (37): the stage from labels (each state label, two
  labels, none, a label that only starts like one), the round and work
  type, Not known for a missing, refused or odd status, the board, Your
  actions, Problems, Activity, Connections, the window title, escaping of
  GitHub text, and every part that opens: its Cancel or Close button, Escape
  on the top part only, the button of each part.
- `tests/js/app-data.test.js` (10): the live source, the snapshot source, a
  file that is not JSON, another schema version, a failed fetch, copies.
- `tests/js/app-words.test.js` (5): the plain-English gate. It paints every
  screen with the sample, a failed read and the live source, and fails on a
  rejected word, a product word, or a sentence over 25 words.
- `tests/unit/AppSnapshot.Tests.ps1` (46): the sample's documents against
  their own readers, the schema's refusals, the job ticket rule, "Closes
  #", the status comment author and count, each failed read, the merge of
  several repositories, and the tool itself with a stand-in for `gh` (two
  pages, a failed call, a 404, base64).

**Mutation checks: 73 applied, 73 caught.** The first run had 3 survivors
and 1 mutation that did not apply; each got a test, and the 4 were run again.

| Area | Mutations | Caught |
|---|---|---|
| Stage, round, work type, status (J01-J09, J34-J35) | 11 | 11 |
| Board, actions, problems, activity (J10-J18, J31-J32) | 11 | 11 |
| Connections and run words (J19-J22, J33) | 5 | 5 |
| Parts that open, Escape, title, escaping (J23-J30) | 8 | 8 |
| Words gate on the page (J36-J38) and the fixture flag (F01) | 4 | 4 |
| Data interface (D01-D07) | 7 | 7 |
| Snapshot writer (P01-P23) | 23 | 23 |
| The tool: pages, exit code, 404 (T01-T04) | 4 | 4 |

**Found on the way, each filed:**

- SF-APP-PROBE-1: how the app reads GitHub itself, measured, then built.
- SF-APP-SNAPSHOT-BOUNDARY-1: the tool's `gh` calls move into the boundary
  folder when SF-BOOTSTRAP-1 merges; two GitHub facts to measure.
- SF-APP-ACTIONS-1: the owner's actions from the app.
- SF-APP-WORDS-1: the instruction limit and the other rules the words gate
  does not check.
- SF-COORDINATOR-HEARTBEAT-1: a record of the coordinator's runs, so the app
  can tell a quiet coordinator from one that stopped.
- SF-APP-LIVE-2: return paths with counts, the filter bar, arrange by where
  a job runs, and paged lists.

### Review round 1 (2026-11-29)

The independent review said FIX FIRST. Each finding and what was done:

1. **The app and the step table read labels two ways.** The step table counts
   every `factory:` label except `factory:needs-owner` as a state label, and
   takes only `round:1` to `round:3`. The app counted only the seven known
   state labels and any round. Fixed: the step table's label reading moved,
   unchanged, into `Get-SfJobLabelState`, which `Get-SfNextStep` now calls.
   The app's `stageOf` follows the same rule, and gives the round too (round
   1 with no round label at To sort, Ready, Merged and Stopped; Not known at
   any other stage). `tests/fixtures/job-labels.json` (19 cases) holds both:
   `tests/unit/StepTable.Tests.ps1` drives `Get-SfJobLabelState` and
   `Get-SfNextStep`, and `tests/js/app.test.js` drives `stageOf`.
   `docs/design.md` section 11 says the rule.
2. **A tab count showed `?` when the jobs were not read.** It now shows "Not
   known", with a test.
3. **The light, dark and phone width claim was not measured.** The text above
   now says that the CSS holds it and that the coordinating session measures
   it.

Notes, each done: the `performed_via_github_app.slug` fact is recorded as
measured (2026-11-29, `factory-sandbox` issue 17) in the code and in
SF-APP-SNAPSHOT-BOUNDARY-1; the tool reads the repository's
`default_branch` and reads both factory files with `?ref=<that branch>`, and
a repository read that fails makes both files a failed read; SF-APP-WORDS-1
now holds the scan of every string literal in the page's script; the
picker's source change does nothing when the picker closed while the list
was read.

**Mutation checks of this round: 13 applied, 13 caught.** The label rule in
PowerShell (4) and in JavaScript (5), the step table's use of the reader
(1), the tab count (1), and the default branch in the tool (2). With the
first round: 86 applied, 86 caught.

**Measured by the coordinating session (2026-11-29, the Claude desktop app's browser pane, http://localhost served from this branch).** With a snapshot read from `factory-sandbox` by `tools/Export-SfAppSnapshot.ps1` (its first real run, read only: 9 job tickets): the page loads with no script error (one HTTP 404 for a missing page icon); every job with an unknown `factory:` label shows under Not known with the reason; with no snapshot file the page says Not known and why. At 375 pixels wide the page does not scroll sideways (scroll width 375) in light and in dark; the light page draws on rgb(237, 240, 244) with rgb(23, 33, 45) text and the dark page on rgb(13, 18, 24) with rgb(228, 233, 240) text; Connections opens and Escape closes it.
