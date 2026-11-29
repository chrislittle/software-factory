# SF-APP-MOCKUP-1: the app that Start-SfApp serves looks and works like the approved mock-up

**OPEN.** Filed 2026-11-29 by the owner. Kind: code.

> **Open board** | Open work | 10 | **SF-APP-MOCKUP-1** | **The app that Start-SfApp serves is nothing like the approved mock-up** |

## What it is

The owner approved a mock-up of the Software Factory app: a desktop console
with a dark status bar and navigation rail, a Live view of the stages with
their stations and job tokens, a side panel (Your actions, Problems,
Activity), table screens, a panel for each job, dialogs, and a light and a
dark theme. Colour marks only what needs a person.

The owner said on 2026-11-29 that the app that `Start-SfApp` serves is
nothing like that mock-up. That is a defect: SF-APP-1 and SF-APP-LOCAL-1
built the data and the server, and the page shows a plain list of columns.

Related: SF-APP-1 (the first slice, the snapshot readers), SF-APP-LOCAL-1
(the local server and the pause), SF-APP-ANY-1 (a viewer that needs no
Claude).

The rules for the rebuild:

- The mock-up names another project and its product words. None of those
  words goes into the app. The app uses the factory's own nouns and the
  vendors' current names.
- Every number and state comes from the app snapshot. A part that the
  snapshot cannot fill shows "Not known" or "Not known yet", never example
  data.
- The only owner actions are pause and resume, through `Start-SfApp`. Other
  buttons of the mock-up are disabled with the reason, or left out.
- The local server's security design stays (design sections 11 and 14.6):
  the session token, the fetches only in `src/app/external`, the
  Content-Security-Policy, the fixed list of files.
- Every panel, dialog and menu has Close or Cancel, and Escape (hard rule 10).

## What it must prove

- node tests lift and run each new function of the page (`tests/js/_harness.js`)
  with the app-snapshot sample: the stations, the filters, the tables, the
  work types, the settings, the return path counts and the search. A part
  the snapshot cannot fill is Not known.
- The words gate paints every screen and finds no rejected or product word,
  and no sentence over 25 words.
- Each new rule has a mutation check that a test catches.
- `Start-SfApp` against `factory-sandbox` (read only) serves the page, and a
  screenshot of each screen sits beside the mock-up, with a list of what
  matches and what does not.
