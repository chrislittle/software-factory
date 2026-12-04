# SF-FACTORY-EVOLVE-1: the design says how the factory itself is versioned and how each target gets a new version

**DONE 2026-12-04.** PR: docs/sf-factory-evolve-1. Filed 2026-12-03 from an owner question. Kind: design.

> **Open board** | Closed since this list was last checked | 1 | **SF-FACTORY-EVOLVE-1** | 2026-12-04. **The design now says how the factory takes a version, what a release holds, how a target names its release, and how an agent updates a target in one pull request that the guard checks.** |

## What it is

The owner said on 2026-12-03: "nothing is captured about how to update
software factory or version it as it evolves".

Today:
- the module version is 0.1.0, and the factory has no releases
  (SF-FACTORY-RELEASES-1);
- the README's "Update the factory" section gives manual Git steps;
- a target keeps its first coordinator workflow (SF-ACTIONS-WORKFLOW-UPDATE-1);
- the Claude Code coordinator reads the factory's `main` at each run, so a
  target gets every change at once, with no version pin;
- a schema change bumps `schemaVersion` (hard rule 1), but nothing moves a
  target's settings file or work-type registry to the new version, except
  the one move to settings version 2 in the bootstrap.

## What it must prove

- A docs/design.md section, "How the factory changes", that says:
  - how the factory takes a version number, and which change bumps which
    part;
  - what a release holds (tag, change log, the schema versions it reads);
  - how a target pins a version, and how it learns that a newer one exists
    (for example a judgement question in the app);
  - how a target's settings file, registry, workflow files, rule files and
    start scripts move to the new version, by an agent, in one pull request
    that the guard checks like any job;
  - what happens when a target runs an older version than its files need
    (a refusal, never a guess);
  - that the factory's own changes go through the same three loops.
- SF-FACTORY-RELEASES-1 and SF-ACTIONS-WORKFLOW-UPDATE-1 point to the
  section.
- An item for each part that is not built.

## Done (2026-12-04)

**What changed.**

- `docs/design.md`, new section 15, How the factory changes. It is at the
  end of the file, so it changes no section that another open branch owns.
  It holds: the terms; what is true today; the version number, and a table
  of which change bumps a schema version and the factory version; what a
  release holds (the commit, the tag and the GitHub release, the change log
  entry, the release record, the module on the PowerShell Gallery); the pin
  (`factoryVersion` and `factoryCommit`) for the cloud scheduled task, the
  GitHub Actions coordinator, the Azure Functions app and the owner's PC;
  the check at the start of each run, which refuses and never guesses; the
  judgement question about a newer release, with its text and the rule for
  its recommendation; the update job and its one pull request; the way
  back; the hook for SF-AGENT-INSTALL-1; the three loops for the factory's
  own changes; the owner's decisions of the section; and a table of what is
  built.
- One line in section 13 and one in section 14.8 point to section 15.
- `README.md`: "Update the factory" has a "Today" part that is true today,
  and a "Coming" list that links each item. "Version" says that a target
  cannot name a factory version yet. Both link the design section.
- `.claude/skills/owner-words/SKILL.md`: the terms of a factory update.
  `tools/Update-SfCopilotInstructions.ps1` ran and changed no file.
- A dated note that names design section 15, with no change to what each
  must prove: SF-FACTORY-RELEASES-1, SF-ACTIONS-WORKFLOW-UPDATE-1,
  SF-FACTORY-PIN-1, SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1,
  SF-ACTIONS-GALLERY-1, SF-AGENT-INSTALL-1, SF-FUNCTION-FALLBACK-1 and
  SF-JUDGEMENT-QUESTIONS-1.

**The decisions of the build session** (the owner can reverse each):

1. The pin is two fields. The owner reads the version, and the hosts run
   the commit. This joins section 14.8 (a version) with finding SR-05 (a
   full commit id), and it finds a tag that moved.
2. The update is a job, not a second run of the bootstrap. The coordinator
   and the guard of the older release check it, so a new release never
   approves itself.
3. The app's snapshot reads the newest release. The owner sees a question
   only in the app, so this needs no timer, no new run and no second write.
4. The recommendation of the question is a rule on the kind of the release,
   not a model's answer.
5. A release is at least Minor when the update job changes a file of the
   target. A Patch changes only the pin and the module copy.
6. The readers take their schema versions from one release record.

**Sources read on 2026-12-04:** GitHub, About releases; GitHub, REST API
endpoints for releases; GitHub, Immutable releases; Microsoft,
`Install-PSResource`. Each address is in section 15. The sentence about
the default branch of a cloud scheduled task is from section 7 (read
2026-11-30). Not verified, and said so in the section: whether a cloud
scheduled task run can check out an older commit, and whether the factory
repository can set immutable releases on its plan.

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1`, a new Describe with 12
tests and 23 cases (105 cases in the file, 82 before):

- the design has the section one time;
- each README link to a heading of the design names a heading (before, a
  wrong anchor passed);
- the README sections "Update the factory" and "Version" link the section;
- the Version section says the version of the module manifest, and says
  "no releases yet" exactly while SF-FACTORY-RELEASES-1 is open;
- the seven items that build the parts name the section;
- each item ID in the section has one item file;
- planted examples for each helper.

Each new test failed before the documents changed, for the right reason:
5 failed, on the heading, the two README sections, the items and the item
IDs.

**Mutation checks: 18 applied, 18 caught.** Each one changed one file and
`git checkout` put it back; `git status` was clean after.

- M01 the design heading renamed: 6 tests failed.
- M02, M03 the link taken out of the Version section, then out of Update
  the factory: the test of that section failed.
- M04 a wrong anchor in another README link: the anchor test failed.
- M05 the README says 0.1.1: the Version test failed.
- M06 "no releases yet" taken out of the Version section: the Version test
  failed.
- M07 SF-ACTIONS-WORKFLOW-UPDATE-1 names section 14: the items test failed.
- M08 an item ID in the section that has no file: the item file test
  failed.
- M09 to M18, one rule of a test helper at a time (the end of a section,
  the version compare, the anchor compare, the item file count, the end of
  the section number, one heading only, each direction of "no releases",
  a missing item file, a missing version sentence): the planted test of
  that rule failed. M18 was caught by an error that the helper threw in
  two planted tests, not by a count.

**What was found on the way.**

- SF-FACTORY-RELEASES-1 and SF-FACTORY-PIN-1 each ask for a schema change
  of `target-settings` for the same need. Both now say that one change adds
  both fields.
- The status line at the top of `docs/design.md` does not name section 15.
  Other open branches change that line, so this branch leaves it
  (SF-DESIGN-SECTION-15-POINTERS-1).
- Section 12 has no row for the decisions of section 15. Another open
  branch adds to section 12, so section 15 holds its own table
  (SF-DESIGN-SECTION-15-POINTERS-1).

**Items filed** for each part that is not built: SF-RELEASE-RECORD-1,
SF-FACTORY-VERSION-CHECK-1, SF-FACTORY-VERSION-QUESTION-1,
SF-FACTORY-UPDATE-JOB-1, SF-SCHEMA-MOVES-1 and SF-FACTORY-OWN-TARGET-1.
For the two places that this branch left: SF-DESIGN-SECTION-15-POINTERS-1.

## Fix round 1 (2026-12-04): the findings of the independent review

The review said FIX FIRST: three to fix and five notes. Each one is fixed
in this branch, after a merge of `main` (PR 75 and PR 76 changed sections
3a, 4b, 6, 7 and 12).

**To fix.**

1. *A check of the pin on the owner's PC stopped the merge command in each
   target whose pin is not the PC's release.* Section 15 now has two kinds
   of part. A coordinator host works for one target and must be the release
   of the pin. The module on the owner's PC is a shared part, with its own
   rule ("A shared part: the factory on the owner's PC"): each write to a
   target runs in the release of that target's pin, the PC keeps one copy
   of each release, a read uses the module that the owner started, and a
   release that the PC cannot get stops only that target. So an update of a
   target needs no step on the PC, and "Patch: no owner step follows" holds.
   The pin keeps its form in each schema version, so a part can read it
   from a file whose other fields it does not know. The check table says
   for each row where it holds. Items: SF-PC-PINNED-RELEASE-1 is new;
   SF-FACTORY-VERSION-CHECK-1 is now the check of a coordinator host only,
   with a test that the PC path does not call it; SF-FACTORY-UPDATE-JOB-1
   proves in the sandbox that the PC needs no step.
2. *Section 9 said one field, a release tag.* Section 9 now names the pin
   as `factoryVersion` and `factoryCommit` and points to section 15, and
   section 15 says that it changes that one line. Section 12 has the five
   rows of section 15, and the second table in section 15 is gone. The
   status line names section 15. SF-DESIGN-SECTION-15-POINTERS-1 is closed
   in this branch.
3. *The reason of the question came from the release kind alone.* The
   release record now holds the facts of a release as counts and yes or no
   values, and a test holds them to the change log. The app takes the
   recommendation and the reason from those facts, by a table with one row
   for each fact, and each count in a sentence is the count of the records.
   A fact that could not be read gives Not known and no recommendation.
   SF-RELEASE-RECORD-1 and SF-FACTORY-VERSION-QUESTION-1 say the same.

**Notes.**

- *"A new release never approves itself" was false for the first update
  job of a cloud target with no pin.* Section 15 names that one exception
  in both places, lists the checks that still hold for that job, and says
  that only the sandbox repositories are in this case. The bootstrap of a
  later target writes the pin (SF-FACTORY-UPDATE-JOB-1).
- *How the owner answers was not defined.* The answer is one comment on the
  control issue, written by `Start-SfApp` as the owner, with the answer
  document of SF-JUDGEMENT-QUESTIONS-1. "Whose answer counts" gives the
  rule: an account in `owners`, and no `performed_via_github_app`. Not
  verified, and said so: whether GitHub shows a comment that another
  account changed.
- *README: "It cannot stay on an older commit".* It now says "Today it does
  not stay on an older commit."
- *The test's list of items was kept by hand and had 7 of 16.* The list now
  comes from the item files: each item that this item filed, and each item
  with a note from it (17 items). Two new tests hold the finder.
- *The ruleset sentence had no source.* It now names
  `docs/owner-actions.md`, Done.

**One more thing found.** A shell here-document turned the backslash
escapes of a regular expression into a line break and a control character
in the test file (CLAUDE.md hard rule 15). The line was written again with
the file-edit tool before any commit, and the diff of this round holds no
control character.

**Item filed in this round:** SF-PC-PINNED-RELEASE-1.

**Mutation checks of this round: 5 applied, 5 caught.** `git status` was
clean after.

- N1 the finder reads only the Filed line; N2 it reads only the note
  heading: the test of the real list and the planted test both failed.
- N3 the end of the item ID in the Filed line is not checked; N5 the end of
  the note heading is not checked: the planted test found a third item and
  failed.
- N4 SF-JUDGEMENT-QUESTIONS-1, which the old hand-kept list did not have,
  names section 14: the items test failed.

The other fixes of this round are sentences of the design and of items. No
test reads them, so they have no mutation check.
