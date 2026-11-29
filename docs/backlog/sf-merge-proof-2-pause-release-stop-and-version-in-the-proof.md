# SF-MERGE-PROOF-2: the pause, the release stop, the version and the layer-2 answer get a home, and the merge proof reads them

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Stage 1: pieces | 13 | **SF-MERGE-PROOF-2** | **The merge proof reads the pause, the release stop, the version and the layer-2 need; the pause is still to prove on the sandbox** |

## What it is

SF-MERGE-PROOF-1 built the merge proof writer (`New-SfMergeProof`) and its
GitHub reads (`Read-SfMergeProofAnswer`). Four fields of the proof have no
home on GitHub yet, so the writer gives null for each, and the guard refuses
every merge as Not known:

- `factoryPaused`: where the owner's pause lives, and who may set it;
- `mergingStoppedForRelease`: where the stop between the release security
  scan and the Release press lives (design section 5, Merging);
- `version`: the item's version line and the version being worked on
  (design section 8, SF-VERSIONS-1);
- `layer2ScanNeeded`: the decider's intake answer (SF-DECIDER-1).

Decide each home in `docs/design.md` first. A home that anybody with write
access can set (a label, a comment) is a forged signal unless its writer is
checked (the security-review skill): say who may set it, and how the reader
checks that.

## What it must prove

- `docs/design.md` names the home of each of the four, and who may set it.
- Pester tests with recorded answers: each field is true or false when its
  read works, and null when its read fails.
- A pause or a release stop set by an account that may not set it does not
  read as set, and does not read as not set: the field is null.
- On the sandbox: a paused factory gives `factoryPaused: true`, and the guard
  refuses with "The factory is paused."

## Built so far (2026-11-29)

Branch `feat/sf-merge-proof-2`. Everything but the sandbox proof is built.
The coordinating session runs the sandbox proof: it needs a settings file of
version 2 on the sandbox's main, a control issue and an owner's label. This
item stays OPEN until then.

**The homes, in `docs/design.md`** (sections 4, 5, 6 and 8, written first):

- The pause and the release stop are the labels `factory:paused` and
  `factory:release-stop` on the control issue (`controlIssue` in the
  settings). A label counts only when an account in `owners` made the newest
  `labeled` event. A label on the issue that another account set is Not
  known. A label that another account removed after an owner set it is Not
  known. A label that is not on the issue, and that no owner set, is false.
- The version is the item file's `> **Version** | x.y.z |` line, from the
  item file that the job ticket's text names, read from main at
  `mainHeadCommit`. No line gives no version. The version in work is
  `versionInWork` in main's settings, or null when no version is in work.
- The layer-2 scan need is a rule: a changed path, or the old path of a
  renamed file, on `layer2ScanPaths` (`Test-SfRiskyPath -Layer2Scan`).
  Design section 6 and SF-DECIDER-1 say the decider no longer answers it.

**The settings file, `target-settings` v1 -> v2.** Three new required
fields: `owners` (logins, at least one), `controlIssue` (a number or null),
`versionInWork` (x.y.z or null). The schema, the three samples, the reader's
field table and `docs/schema-changes.md` changed together.
`Read-SfTargetSettings` refuses version 1 by name, and says to add the three
fields. The reader now also refuses a text that ends in a line break where a
pattern applies: a .NET `$` let it through.

**The bootstrap** writes version 2: the account `gh` runs as is the one
owner, and `controlIssue` and `versionInWork` are null. Your actions names
both. With no `gh` account, the bootstrap stops and writes no settings file.
It makes the two new labels.

**The merge proof.** `Read-SfMergeProofAnswer` (GET only) reads the job
ticket, the item file it names on main, and the control issue's labels and
issue events (all pages). The pure parts are in
`src/SoftwareFactory/Private/mergeproof/MergeProofOwnerFields.ps1`. Settings
that the reader refuses make all four fields null, and no control issue is
read. The merge proof schema's descriptions of the four fields say where
each comes from; the shape did not change, so its version stays 2.

**Recorded answers.** `tests/fixtures/merge-proof/sandbox-control.json`:
GET answers from `factory-sandbox` on 2026-11-29 (the issue events and labels
of issue 8, job ticket 15 and its item file on main), with the owner's handle
replaced. A label set again while it was on gave a second `labeled` event
with no `unlabeled` event between. The events of one second came in the
order of their ids.

**Tests.** `tests/unit/MergeProof.Tests.ps1`: 20 label cases for each of the
two labels; the guard's sentences for a pause and a release stop that an
owner set, and Not known for another account; owners from main's settings;
login case; the control issue named, not named, or another number; events on
two pages; events not in GitHub's shape; the version cases (line, no line,
fenced, two lines, not x.y.z, versionInWork null, issue text with no path,
two paths, a path in another folder, an item file not on main, an answer for
another path); the layer-2 need (paths, a renamed file, no changed file).
With main merged in and a trusted SHIP, the guard now allows the recorded
pull request. `tests/unit/Settings.Tests.ps1`, `tests/unit/Bootstrap.Tests.ps1`,
`tests/unit/BootstrapRun.Tests.ps1` and `tests/unit/Guard.Tests.ps1` follow
version 2.

**Mutation checks: 50 applied; 49 caught, and 1 survived.** Each was applied
alone and restored with `git checkout`. The reader: version 1 accepted, no
sentence for version 1, no owner, an owner of any form, a null control issue
refused, the control issue optional, a loose version in work, a line break
at the end, the owners not checked. The bootstrap: a fixed owner, no stop
without a `gh` account, no control issue action, no version in work action,
no pause label, version 1 written. The labels: case of the label, on while
the events say off, on by another account, a label gone with no event, a
removal by another account, a label set again by another account, time
order, id order in one second, case of the login, an event with no label
name, an event with no id or time, case of an event's label, every removal
by another account. The writer: the control issue answer not checked, the
two labels swapped (2), the layer-2 need always false. The version: the
item file answer not checked, a fenced line read, two lines read, a value
not x.y.z read, a fixed version in work, a path in another folder, a name
that goes on after .md (3), the same path two times, no settings. The
layer-2 need: the old path left out, an empty list. The reads: the item file
at the head, the job ticket's events, the job ticket's labels, the pull
request read as the job ticket. Found on the way: one mutation (an old
removal kept after an owner sets the label again) survived. It was written
up here as a line no reader needed, and the line was removed. That was
wrong: it was a missing test, and the rule itself was too weak (the review
round below). Two survived at first (the
same path two times; a full stop after a path): the path rule now ends a
path at a full stop, and two tests were added. Both are caught now.

**Left out, each its own item:** SF-GUARD-VERSION-NONE-1 (an item with a
version while no version is in work is Not known, not its own refusal);
SF-CONTROL-ISSUE-JOBS-1 (the app and the coordinator take the control issue
for a job ticket); SF-OWNER-LABEL-APP-1 (since closed in this branch: only
the owner's own write, with no GitHub App, counts); SF-JOB-TICKET-ITEM-PATH-1 (the
issue text that names the item file can be edited, and no writer names the
path yet). The shape of an `unlabeled` event goes to SF-MERGE-PROOF-SANDBOX-1.

## Review round 1 (2026-11-29)

The independent review said FIX FIRST.

- **MUST FIX, done.** Another account could clear an owner's pause: owner
  on, other off, other on, other off read as false. A removal by another
  account after an owner set the label is now sticky: only an owner's own
  event clears it. A label that went with no event after such a removal is
  Not known too. New cases, for both labels: those four events (Not known);
  owner on, other off, other on, with no unlabeled event (Not known); other
  on and off two times with no owner (false); owner on, other off, owner on,
  owner off (false).
- **Taken from the notes, done.** The item file the job ticket names must be
  in the pull request's changed files, added or modified; otherwise the
  version is Not known. A list of changed files that is not whole gives Not
  known too. Design section 8 says so. SF-JOB-TICKET-ITEM-PATH-1 now holds
  only the job ticket writer.
- **Mutation checks of this round: 7 applied, 7 caught.** The removal not
  sticky (the old rule, the one that survived before); an owner's event
  never clears it; a label gone with no event after such a removal reads as
  off; the item file not bound to the pull request; a renamed or removed
  item file counts; a list of changed files that is not whole counts; any
  changed file binds the item.
