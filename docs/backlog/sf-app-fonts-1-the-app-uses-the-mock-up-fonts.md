# SF-APP-FONTS-1: the app uses the IBM Plex fonts of the mock-up on every PC

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 45 | **SF-APP-FONTS-1** | **The app shows the IBM Plex fonts of the mock-up only on a PC that has them installed** |

## What it is

Design A names Source Sans 3 (SF-APP-DESIGN-A-1), and the page now asks for that
font, then Segoe UI. So the font of this item is Source Sans 3, and the words
below about IBM Plex are from before design A. The first approved mock-up loads IBM
Plex Sans, IBM Plex Sans Condensed and IBM Plex Mono from Google Fonts. The page that `Start-SfApp` serves has a
Content-Security-Policy with `default-src 'none'` and no `font-src`, and the
server serves a fixed list of files (design section 11). So the page loads
no font from the web. SF-APP-MOCKUP-1 asks for IBM Plex first and falls
back to the system fonts (Segoe UI and Consolas on Windows).

To match the mock-up on every PC, the font files go into `src/app/`, the
server's fixed list of files grows by those files, and the policy gets
`font-src 'self'`. That changes the local server's security design, so it
goes into `docs/design.md` first. The IBM Plex fonts have the SIL Open Font
License; whether that license fits this repository is for this item to
check.

## What it must prove

- Pester tests of the file map: each font file is served with its type, and
  any other path still gets HTTP 404.
- The policy test reads `font-src 'self'` and nothing wider.
- A screenshot on a PC with no IBM Plex installed shows the fonts.
