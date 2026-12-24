# SF-FACTORY-VERSION-CHECK-1: a coordinator of another factory version than the target names does nothing, and says why

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: code. Waits for the scope freeze to end (design section 14.10), and for the pin (SF-FACTORY-RELEASES-1, SF-FACTORY-PIN-1).

> **Open board** | Open work | 82 | **SF-FACTORY-VERSION-CHECK-1** | **A coordinator run of one factory version can act on a target whose files are for another version** |

## What is wrong

Design section 15, The check at the start of each run. Today each reader
refuses a schema version that it does not know. Nothing compares the
factory that runs with the factory that the target names:

- The owner's PC is a shared part, with its own rule and its own item
  (SF-PC-PINNED-RELEASE-1). This item puts no check of the pin on the PC.
- The GitHub Actions coordinator runs the module copy. The settings file
  does not name the commit of that copy.
- The reason of a refused settings file names the schema version. It does
  not name the factory version that runs, or the versions that it reads.

## What to build

- One function, with no external call, that compares the pin
  (`factoryVersion` and `factoryCommit` of the settings file) with the
  factory that runs: its version from the manifest, and its commit where
  the module runs from a clone or from the module copy.
- `Invoke-SfCoordinatorRun` calls it first, on a coordinator host. On a
  difference it does nothing, and it reports one reason in plain words
  that names both versions, or both commits.
- The pin keeps its form in each schema version (design section 15, The
  pin). So the function reads the pin of a settings file whose other
  fields the release does not know, and reads no other field of it.
- The reason of a refused settings file also names the factory version
  that runs, and each schema version that it reads
  (SF-RELEASE-RECORD-1).
- The bootstrap and the update command do not refuse on a different pin:
  each one runs a newer release on purpose, and only writes a pull request.
- `Start-SfApp` and `Test-SfFactoryReady` show both versions as one line,
  and the app shows a coordinator's refusal in Problems. This changes the
  `app-snapshot` schema, with its version bump.
- A read of the running commit is an external call (`git`), so it lives in
  the boundary folder (CLAUDE.md hard rule 2).
- The app shows the floor of risky paths of its own factory version
  (SF-APP-RISKY-FLOOR-1). A target whose module copy is another version can
  have another floor. The line with both versions tells the owner that
  the versions differ.

## What it must prove

- A Pester test for each row of the table in design section 15: the same
  version and commit pass; an older version, a newer version and another
  commit each refuse, with the reason that the table gives.
- A mutation check for each refusal.
- A Pester test: a pin that could not be read is Not known, never a pass.
  A mutation check: the catch changed to "passed" fails the test.
- A Pester test: after a refusal, the coordinator run makes no write (the
  boundary is mocked, and the count of calls is exactly 0).
- A Pester test: a settings file of a schema version from before the pin
  gives no refusal, and the run goes on as today. A file of a later
  version with no pin is refused.
- A Pester test: the function is not called on the owner's PC path of the
  merge command, so a PC with another module version does not stop a
  merge (SF-PC-PINNED-RELEASE-1 holds the PC rule).
- A kill-resume test: a run that stops after the check and runs again
  gives the same one reason, with no second write.
- Each reason sentence passes the owner-words rules.
- One run in `factory-sandbox`: the pin names one release, a run of
  another release does nothing, and the report names both versions.
- This item changes what a coordinator run does before a merge, so it
  gets the security pass (AGENTS.md section 5).
