# SF-GUIDE-IMAGES-1: the user guide's screenshots are made again from the demo when the app changes

**OPEN.** Filed 2026-11-29 by SF-USER-GUIDE-1. Kind: code.

> **Open board** | Open work | 96 | **SF-GUIDE-IMAGES-1** | **The user guide's screenshots were made by hand from the demo, and nothing makes them again when the app changes** |

## What it is

SF-USER-GUIDE-1 put 19 PNG screenshots of the demo into
`docs/images/guide/`. A script in the build session's scratch folder made
them: headless Microsoft Edge opened `src/app/index.html?demo` as a local
file, at 1280 by 800 in the light theme, and took each screen over the
Chrome DevTools Protocol. The script is not in the repository.

Two things can go wrong:

- When the app changes a screen, the picture in the guide still shows the
  old screen. No test sees it.
- A text scan cannot read pixels. `NoLiveIdentifiers` and `FactoryWords`
  read words; they cannot see a real repository name in a screenshot. Only
  the rule "screenshots come from the demo" keeps a real target out, and
  nothing checks it. (`FactoryWords` skips picture files since
  SF-USER-GUIDE-1: their bytes matched a word by chance.)

## What it does

- A tool `tools/Update-SfGuideImages.ps1` makes every guide picture again
  from the demo only, with a fixed size, theme and list of screens. The
  external call is a local browser, not GitHub; say where it lives under
  hard rule 2 before it is built.
- The list of screens and crops lives in one file that the tool and a test
  read.

## What it must prove

- A test fails when the guide shows a picture that the list does not name,
  or the list names a picture that the guide does not show.
- The tool refuses any address that is not the demo (`index.html?demo` as a
  local file, or `Start-SfApp -Demo`), with a planted test.
- One run of the tool on a changed screen gives a new picture, and the
  owner sees the change in the pull request.
- `docs/images/guide/routing-rules.png` shows the Routing rules screen
  after SF-ROUTE-BUILDER-HOST-1: the risky job sentence, and the complex
  places of the PC and Anthropic's cloud.
- Every picture that SF-APP-HONEST-1 (2026-12-24) left out of date shows the
  screen of today: `live-view.png`, `versions.png`, `releases.png`,
  `repository.png`, `work-types.png`, `work-type-panel.png`,
  `routing-rules.png`, `version-rules.png`, `compute.png`, `settings.png` and
  `job-panel.png`. Those screens now name the file and the field of each
  value, and say which values the factory does not use yet.
- `repository.png`, `backlog.png` and `job-panel.png` show the demo of
  SF-CI-AFTER-REVIEW-1 (2026-12-31): a job at Review has no pull request. The
  text of `repository.png` in the guide counts the open pull requests.
- Every picture shows the words of SF-APP-WORDS-1 (2026-12-24). The top bar
  says "In work" and "The example data has the date", where each picture of a whole
  screen says "Working on" and "The example data is dated". A builder station
  says "Jobs at Build", the Versions screen says "In work", and the pause
  dialog says that the factory does not merge while the label is there.
