# SF-USER-GUIDE-1: a new owner has a user guide that goes past the quick start

**DONE 2026-11-29.** PR: docs/sf-user-guide-1. Filed 2026-11-29 by SF-README-REVIEW-1 at the owner's request. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-USER-GUIDE-1** | 2026-11-29. **A new owner has a user guide with each screen of the control panel, each daily task and screenshots of the demo** |

## What it is

README.md holds a quick start of at most 12 lines and a short description
of each kind of team. A new owner also needs to know how to do daily work:

- how to write a backlog item file that the factory can take;
- how to read the control panel, each screen and each state;
- what to do for each line of Your actions;
- how to merge a job with the merge command, and what each refusal of the
  guard means;
- how to pause the factory, and how to remove the pause.

The guide is in ASD-STE100 with real terms only (CLAUDE.md hard rule 9). It
states only what is true on `main`. A step that is not built says so, with
its item ID.

README.md names this item under "Coming". Change that line to a link when
this item closes.

## What it must prove

- Each command in the guide matches the real parameters: the guide is read
  by the same checks as `tests/unit/ReadmeQuickStart.Tests.ps1`, or a test
  of its own with a planted defect.
- The gates ProductNames, FactoryWords and NoLiveIdentifiers read the guide.
- A reader who did not build the factory follows the guide in a sandbox
  repository, and the result goes into the Done section.

## Done (2026-11-29)

**What changed.** `docs/user-guide.md` is the user guide for a new owner,
in ASD-STE100, with a table of contents: what the control panel is; how to
open it (`Start-SfApp -Repository`, `Start-SfApp -Demo`, `src/app/demo.html`)
and stop it; the parts of the page; the top bar; each screen in the order of
the left menu, with what "Not known yet" and "Not known" mean there and a
link to the item of each part that is not built; the job panel; the daily
tasks (write a backlog item, open a job ticket by hand, watch, Your actions,
the merge command and the lines of each guard refusal, the pause); what to do
when a read is Not known; how to stop; and a word list. Every sentence was
checked against `src/app/index.html`, `docs/design.md`, the guard's refusal
texts and the merge command on `main`. The guide names no item ID in its
text; it links the item files, as the README does.

README.md links the guide under "Use the factory" (the "Coming" line is
gone), in "Where to go" and in the documentation map.

**Screenshots.** 19 PNG files in `docs/images/guide/`, from the demo only:
headless Microsoft Edge opened `src/app/index.html?demo` as a local file,
1280 by 800, light theme, over the Chrome DevTools Protocol. Each is at most
150 KB and has alt text that says what it shows. The script stayed in the
session's scratch folder; SF-GUIDE-IMAGES-1 brings a tool into the
repository. No server was started; no Edge process was left running.

**Tests.**

- `tests/unit/ReadmeQuickStart.Tests.ps1`: the guide goes through the
  README's command check (every factory command, parameter, parameter set
  and value is real) and link check, read from the docs folder. Its own
  checks: each heading link of the contents names a heading (GitHub's
  anchor rule, with planted headings), each picture has alt text and is a
  PNG of `docs/images/guide`, each file there is shown and is at most
  250 KB, and the prose holds no factory item ID, no rejected word and no
  "team". Seven planted problems are each found; planted good text passes.
  The command check found five bare `Start-SfApp` code spans in the first
  draft (it reads each as a command with no `-Repository`); they are plain
  words now.
- `tests/unit/ProductNames.Tests.ps1`: the guide is in the scan, and it says
  "formerly routine" and "formerly Copilot coding agent" once.
- `tests/unit/FactoryWords.Tests.ps1`: picture files (png, jpg, gif, ico,
  webp) are not read as text. The PNG bytes matched a short case-sensitive
  word by chance; these are the first binary files in the repository. A test
  proves a picture file exists to skip, none is read, and the guide and the
  svg pictures still are. `NoLiveIdentifiers` reads every file as before (it
  passed on the PNG bytes); a text scan cannot read pixels, which is
  SF-GUIDE-IMAGES-1.

**Mutation checks: 13 applied, 13 caught.** A wrong parameter in the guide;
a link to an item file that does not exist; a contents link to no heading; a
picture with no alt text; an item ID in the text; the word "team"; a
picture that the guide does not show; the picture limit set to 50 KB; no
README link to the guide; an old product name in the guide; no "formerly
routine" in the guide; the guide left out of the ProductNames scan; picture
files read by FactoryWords. Each failed the test of its own rule, and each
file was restored (`git status` clean).

**Left out, each its own item.**

- SF-GUIDE-SANDBOX-1: a reader who did not build the factory follows the
  guide in `factory-sandbox` (the third line of What it must prove; a build
  session cannot do it).
- SF-GUIDE-IMAGES-1: a tool makes the screenshots again from the demo, and
  a test shows when the app and the pictures differ.