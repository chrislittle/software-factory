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
