# SF-FACTORY-VERSION-CHECK-1: a factory of another version than the target names does nothing, and says why

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: code. Waits for the scope freeze to end (design section 14.10), and for the pin (SF-FACTORY-RELEASES-1, SF-FACTORY-PIN-1).

> **Open board** | Open work | 82 | **SF-FACTORY-VERSION-CHECK-1** | **A coordinator run or a merge command of one factory version can act on a target whose files are for another version** |

## What is wrong

Design section 15, The check at the start of each run. Today each reader
refuses a schema version that it does not know. Nothing compares the
factory that runs with the factory that the target names:

- The merge command on the owner's PC runs the module that the PC has. It
  can be older or newer than the coordinator's module.
- The GitHub Actions coordinator runs the module copy. The settings file
  does not name the commit of that copy.
- The reason of a refused settings file names the schema version. It does
  not name the factory version that runs, or the versions that it reads.

## What to build

- One function, with no external call, that compares the pin
  (`factoryVersion` and `factoryCommit` of the settings file) with the
  factory that runs: its version from the manifest, and its commit where
  the module runs from a clone or from the module copy.
- `Invoke-SfCoordinatorRun` and the merge command call it first. On a
  difference they do nothing, and they report one reason in plain words
  that names both versions, or both commits.
- The reason of a refused settings file also names the factory version
  that runs, and each schema version that it reads
  (SF-RELEASE-RECORD-1).
- The bootstrap and the update command do not refuse on a different pin:
  each one runs a newer release on purpose, and only writes a pull request.
- `Start-SfApp` and `Test-SfFactoryReady` show the difference as one line,
  and the app shows the refusal in Problems. This changes the
  `app-snapshot` schema, with its version bump.
- A read of the running commit is an external call (`git`), so it lives in
  the boundary folder (CLAUDE.md hard rule 2).

## What it must prove

- A Pester test for each row of the table in design section 15: the same
  version and commit pass; an older version, a newer version and another
  commit each refuse, with the reason that the table gives.
- A mutation check for each refusal.
- A Pester test: a pin that could not be read is Not known, never a pass.
  A mutation check: the catch changed to "passed" fails the test.
- A Pester test: after a refusal, the coordinator run makes no write, and
  the merge command makes no merge call (the boundary is mocked, and the
  count of calls is exactly 0).
- A kill-resume test: a run that stops after the check and runs again
  gives the same one reason, with no second write.
- Each reason sentence passes the owner-words rules.
- One run in `factory-sandbox`: the pin names one release, a run of
  another release does nothing, and the report names both versions.
- This item touches the merge command, so it gets the security pass
  (AGENTS.md section 5).
