# SF-CHANGELOG-WATCH-TEXT-1: the agent of the weekly release notes check reads the text of each GitHub changelog entry

**OPEN.** Filed 2026-12-17 by SF-CHANGELOG-WATCH-1. Kind: code.

> **Open board** | Assessed and recorded, not wanted yet | 30 | **SF-CHANGELOG-WATCH-TEXT-1** | **The weekly release notes check gives the agent only the title of each GitHub changelog entry** |

## What is wrong

The `notes` job of `.github/workflows/changelog-watch.md` reads the GitHub
changelog index page. The index gives each entry's date, title, type and
labels, and no text. The agent's network is gh aw's default list, so it
cannot read the entry's own page. So the agent judges each GitHub entry by
its title only, and writes "not verified" for the rest.

On 2026-12-17 the title "pull_request_target enforcement begins December 2"
was enough to find SF-ACTIONS-HOST-PRT-POLICY-1. A title that hides its
effect is not.

## What to do

- The `notes` job reads the page of each GitHub entry in the window (about
  30 to 60 a week), takes the text of its article, and puts it in the full
  list for the agent. The issue copy stays titles and links.
- A page that cannot be read is "Not read" for that entry, never "no
  change".

## What it must prove

- A test on a made-up entry page: the reader takes the article text and
  leaves out the site's menus.
- A test: an entry page that cannot be read is "Not read" in the list, and
  the run fails.
- One run, with the run id: the full list holds the text of each GitHub
  entry.
