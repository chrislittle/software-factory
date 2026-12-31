# SF-APP-FONTS-1: the app uses the font of its design on every PC

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Changed 2026-12-31 by SF-APP-DESIGN-A-1: the font is Source Sans 3 now, not IBM Plex. Kind: code.

> **Open board** | Open work | 45 | **SF-APP-FONTS-1** | **The app shows Source Sans 3, the font of its design, only on a PC that has it installed** |

## What it is

Design A names one font, Source Sans 3, then Segoe UI (SF-APP-DESIGN-A-1). The
page that `Start-SfApp` serves has a Content-Security-Policy with
`default-src 'none'` and no `font-src`, and the server serves a fixed list of
files (design section 11). So the page loads no font from the web. It shows
Source Sans 3 only when the PC has it.

To match the design on every PC, the font files go into `src/app/`, the
server's fixed list of files grows by those files, and the policy gets
`font-src 'self'`. That changes the local server's security design, so it
goes into `docs/design.md` first. The license of the font, and whether it fits
this repository, is for this item to check.

## What it must prove

- Pester tests of the file map: each font file is served with its type, and
  any other path still gets HTTP 404.
- The policy test reads `font-src 'self'` and nothing wider.
- A screenshot on a PC with no Source Sans 3 installed shows the font.
