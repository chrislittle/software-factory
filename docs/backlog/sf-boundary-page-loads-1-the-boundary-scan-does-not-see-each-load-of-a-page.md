# SF-BOUNDARY-PAGE-LOADS-1: the boundary scan does not see each way that the app can load from another host

**OPEN.** Filed 2026-12-24 by SF-GATES-2. Kind: code, tests only. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 146 | **SF-BOUNDARY-PAGE-LOADS-1** | **The app can load a file from another host in ways that the boundary scan does not see** |

## What it is

`tests/unit/Boundary.Tests.ps1` finds a tag of a page (`.html`) that names
another host in `src`, `href`, `action`, `formaction`, `background`, `poster` or
`data`, and a refresh in a `meta` tag (SF-GATES-2). It does not find these forms
outside `src/app/external/`:

- `url(https://...)` and `@import` in a `<style>` or in a `.css` file;
- `srcset`, and the `ping` of a link;
- `import` from an address in a script (`import('https://...')`);
- an address that a script sets (`tag.src = 'https://...'`,
  `location = '...'`), and a `src` that holds a run-time value;
- an address with character codes in it (`&sol;&sol;example.com`,
  `https&colon;//example.com`, `&#58` with no `;`) or with a control character
  in front of it, and a `srcdoc` with character codes;
- a page with another extension (`.htm`, `.xhtml`), and a script inside an
  `.svg` file.

The app has none of the first three forms today: a search of `src/app` on
2026-12-24 found none.

## What it must prove

- A planted case for each form: the scan finds it. Or a decision in this file
  that the form stays, with the reason.
- A planted case of the same form that names a local file: the scan finds none.
- The repository check still passes, or each finding moves into the boundary
  folder.
- A mutation check for each new rule of the scan.
