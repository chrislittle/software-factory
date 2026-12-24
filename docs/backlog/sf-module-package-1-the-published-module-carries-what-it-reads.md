# SF-MODULE-PACKAGE-1: the published module carries every file it reads, and a fixed module id

**DONE 2026-12-24.** PR: fix/sf-module-package-1-the-package-holds-what-it-reads.
Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODULE-PACKAGE-1** | 2026-12-24. **A tool makes the folder of the module package with every file that the module reads, and the module has a fixed id. Nothing is published** |

## What is wrong

SF-INSTALL-NOVICE-1 made the module manifest ready for the PowerShell
Gallery. Two things stop a package built from `src/SoftwareFactory` alone:

- The module reads files from the repository folders around it.
  `Get-SfWorkTypeSchemaText` reads `../../../../schemas/work-types.schema.json`
  from the module folder, and other readers may do the same. A package holds
  only the module folder, so those reads fail after an install from the
  Gallery.
- The manifest has no GUID. `tests/unit/NoLiveIdentifiers.Tests.ps1` refuses
  every id that is not a placeholder, so a module id needs its own allowance
  in that test, for the manifest only.
- `FunctionsToExport` names each Public function by hand, and
  `tests/unit/ModulePackage.Tests.ps1` fails when one is missing. Done for
  `Invoke-SfCoordinatorRun`: SF-INSTALL-NOVICE-1 added it when it merged
  feat/sf-coordinator-1 from main (2026-11-29).

Publishing itself is SF-GALLERY-PUBLISH-1.

## What it must prove

- A test that copies only the package's files to a temporary folder,
  imports the module from there, and runs `Invoke-SfBootstrap -PlanOnly`
  (mocked boundary) and `Test-SfFactoryReady` (mocked boundary).
- A test that the manifest's GUID is the one allowed id, with a planted
  second id in another file that still fails the identifier test.


## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", names one more file that the
package must hold: the release record (SF-RELEASE-RECORD-1). The readers
take their schema versions from it, so a package with no record cannot read
a settings file.

## Added 2026-12-04 (SF-AGENT-INSTALL-1)

Design section 16: an AI agent reads `docs/agent-guide.md` from the factory
before it installs, updates or checks a target. Today it reads the file
from a clone. A module from the PowerShell Gallery has no `docs` folder. So
the package also holds the agent guide, and the prompts in the README say
where the guide is in an installed module. A test reads the guide from the
copied package.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 10 (blocks v1): the one install method cannot ship. The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`), and the manifest has no GUID. The review orders the work: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2.

## Added 2026-12-24 (SF-SHARING-FILES-1)

The MIT licence says that each copy holds the copyright line and the licence
text. The `LICENSE` file is at the root of the repository, outside the module
folder. So a package built from `src/SoftwareFactory` alone does not hold it.
The package must also hold `LICENSE`. The test that copies only the package's
files checks that the file is there and is the same as the one at the root.

## Done (2026-12-24)

The branch is stacked on
`fix/sf-bootstrap-branch-reuse-1-a-merged-branch-does-not-block`, which is
stacked on SF-BOOTSTRAP-VOUCH-2 and SF-BOOTSTRAP-BASE-RACE-1. Nothing is
published, and no tool of this item calls the PowerShell Gallery.

**The readers.** Eight places read a file beside `src/`: seven schema readers
(the decider input too, which the list of this item did not name) and
`Start-SfApp`. The factory source read git there. Each one now asks
`Get-SfFactoryFilePath` or `Get-SfFactoryCloneRoot`
(`src/SoftwareFactory/Private/layout/FactoryFile.ps1`). The design section
14.6, What the package holds, has the three places of the module and the sign
of each. A clone needs the factory's own schema beside `src/`. A missing file is an error that names it.

**The package.** `tools/Build-SfModulePackage.ps1` makes the folder: the
files of the module in the commit of the clone, the schemas, the files that `Start-SfApp`
serves, `docs/agent-guide.md`, `LICENSE` and the mark `factory-package.txt`. The
repository keeps one copy of each file. The tool refuses a folder in the
clone, also through a link, and a folder that is there. It takes the bytes
from the commit, checks each against its blob id, and refuses a link. It says
when the clone has a change that no commit holds.

**The release record.** There is none yet (SF-RELEASE-RECORD-1 is open), and
this item makes none. That item puts it in the module folder, and the tool
packs each file there.

**The factory source.** An installed package, a module copy, a folder with no
mark and a folder with no `.git` of its own are each Not known, and no git
runs. In a clone, git must answer for the clone itself, and the commit must be
a commit of the factory. The plan says it in plain words. The bootstrap of an installed module
then stops when the GitHub Actions coordinator is on: SF-PACKAGE-MODULE-COPY-1.

**The module id.** One random value in the manifest.
`tests/unit/NoLiveIdentifiers.Tests.ps1` allows that value in that file only.

**Tests.** `tests/unit/ModuleLayout.Tests.ps1` (39, new) has the three
places, each refusal, and the gate: no part of the module makes a path that
leaves the module folder. `tests/unit/ModulePackage.Tests.ps1` (31, 6 before)
runs the package from `Modules/SoftwareFactory/<version>` in a process of its
own: `Invoke-SfBootstrap -PlanOnly`, `Test-SfFactoryReady`, each schema, the
page, the agent guide, and the start script of a worker. The schemas, the
page and the guide of that copy have a mark, so an answer from the clone
fails. One more test loads the module copy of a target.
`tests/unit/NoLiveIdentifiers.Tests.ps1` has 7 more. One test of
`tests/unit/ActionsBootstrap.Tests.ps1` now gives the module folder, because
the check of the module copy moved.

**Mutation checks (before the review): 58 applied, 58 caught.** The first run had 1 survivor of
55: the check of the path itself. Its test passed because the file was not
there. The test now asks for the refusal of the path. Not mutated: the checks
of the exit codes of git in the tool.

**Found by the full suite.** The gate that the coordinator never merges reads
the resolver too, because the coordinator's readers call it. The resolver now
uses only what the lists of that gate hold. The gate is not changed. The 13
mutation checks of the resolver ran again after that change. Two tests of
`tests/unit/JsonListRead.Tests.ps1`, new on `main`, gave the field that
SF-BOOTSTRAP-BRANCH-REUSE-1 replaced. They now give `bootstrapBranches`.

**Not verified.** How the PowerShell Gallery treats the files, and an install
with `Install-PSResource`: SF-GALLERY-PUBLISH-1 has both as proofs.

**Also changed.** SF-APP-LOCAL-2 and SF-GALLERY-PUBLISH-1 have a note, the
agent guide says what an installed module holds, and the README names the path
of the guide.

**New item.** SF-PACKAGE-MODULE-COPY-1. SF-MODULE-COPY-LICENSE-1.
SF-MERGE-COMMAND-INSTALLED-1.

## Review round 1 (2026-12-24)

The review said FIX FIRST. The security pass was CLEAN, with one note.

1. **Must fix, done.** A module at `src/SoftwareFactory` of any repository was
   read as a clone, so files of another repository could go into a target.
   The first version of this item claimed a definite sign, and the sign was
   a folder name. Now the resolver needs the factory's own schema beside
   `src/`. The factory source needs git to answer for the clone itself, and a
   commit with the module id and that schema. The id is still in one file.
   git also gets no variable that names another repository (`GIT_DIR` and
   the like).
2. **Must fix, done.** The package tool listed files with git and copied them
   from the working tree, so a link took in a file from outside the clone.
   Now it reads the blobs of one commit, and refuses each mode but 100644 and
   100755. The version and the list of app files come from the commit too.
   The words "Do not publish" are gone: a change that no commit holds is not
   in the package, and the tool says that.
3. **Must fix, done.** SF-DELIVERY-ROUTE-1 said that the module cannot be
   published. SF-PC-DESKTOP-TASK-RUN-1 and SF-INSTALL-CLEAN-PC-1 had
   sentences of the same kind. Records of a past date stay as they are.
4. **Note, done.** The check that the output folder is outside the clone
   follows links, also in a folder above.
5. **Note, done.** The help comments of `DeciderRun.ps1` and `JobFacts.ps1`,
   and two of `BootstrapPlan.ps1`.
6. **Filed.** SF-MODULE-COPY-LICENSE-1 and SF-MERGE-COMMAND-INSTALLED-1.
7. **Security note.** SF-GALLERY-PUBLISH-1 now says that the publish step
   refuses a commit that is not on `origin/main`.
8. The review-traps skill has the two new kinds.

**Tests.** `ModuleLayout` has 59 (39 before) and `ModulePackage` 41 (31
before). The new tests use real git in small repositories. The package of the
tests now comes from a small clone with one commit of the files that are
here: the tool reads a commit, so a package of this repository would not show
a change that is not committed yet.

**Mutation checks: 79 applied, 79 caught.** The first run had 7 survivors.
Four had no test: the two folder names, the id under another name, and a link
to a folder below a link. Each has a case now. Three changed a module file
that was not committed, so the package did not hold the change. The small
clone closes that. All 7 ran again. Not mutated: the checks of the exit codes
of git, and the variables of git one by one.

## Review round 2 (2026-12-24)

The re-check found every point of round 1 resolved, and one new fault in the
tests. The security pass comes after it.

1. **Must fix, done.** Five tests matched a sentence in the error text of a
   child `pwsh`, which is cut into lines at the width of the terminal. In a
   terminal of 120 columns, 1 of the 41 tests failed. Now one helper runs the
   tool, and the child prints the message as the tool threw it. The
   powershell-traps skill has the trap.
2. **Note, done.** The package tool told its user to run the bootstrap. The
   message now says "Run this from a clone of the factory".
3. **Note, written down.** A fork with a full copy of the module and the
   schemas passes as the factory. Design section 14.6 says so.

**Checks of round 2.** `ModulePackage` passes 41 of 41 with no terminal and in
a terminal of 120 and of 80 columns. Mutation checks: 6 applied, 6 caught
(four refusals of the tool and two sentences). The re-check said SHIP, and the
security pass of the whole change was CLEAN with 0 to fix.

**The first CI run failed** (pull request 185, on Linux and on Windows). Both
causes were in the tests. A child process needed `GH_TOKEN` from the PC that
ran it, and CI has none: the test now sets a false value. On Windows, Pester
followed the folder links that the tests left, and one of them was a loop: each
test now removes its links. The second CI run passed each test, but Windows
failed at the end of the file: Pester could not delete the read-only files of
the small clone. The file now removes the clone itself. The writing-tests skill
has the three traps.
