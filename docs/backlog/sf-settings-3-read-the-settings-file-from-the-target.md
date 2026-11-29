# SF-SETTINGS-3: the coordinator, the guard and the decider do not read the settings file from the target yet

**OPEN.** Filed 2026-11-28 by SF-SETTINGS-1. Kind: code.

> **Open board** | Open work | 51 | **SF-SETTINGS-3** | **Nothing reads the settings file from the target repository yet, and a refused file does not stop the target's jobs** |

## What it is

SF-SETTINGS-1 made the reader: `Read-SfTargetSettings` takes the JSON text and
refuses a file it cannot read, with every reason. It is pure on purpose, so
nothing yet reads `.factory/settings.json` from the target.

SF-COORDINATOR-1 reads the lock issue number from this file; this item is
the read itself and what a refused file does. Design section 9 says a refused
file is not known, so the jobs of that target
wait for the owner (CLAUDE.md hard rule 13). That needs:

- a read of `.factory/settings.json` from the target's `main` through the
  external call boundary (`src/SoftwareFactory/Private/external/`);
- a read that fails (GitHub does not answer, the file is missing) is not known,
  never a default file;
- a refused file makes each job of the target wait for the owner, and the app
  shows each reason the reader gave, in Problems.

## What it must prove

- Pester tests with the boundary function mocked: a good file is read; a
  missing file, a failed read and a refused file each leave the jobs waiting
  for the owner, with the reason; no job moves on a default file. A mutation
  for each.
- The reasons reach the app as the reader wrote them (a node test of the app
  text, when SF-APP-1 builds Problems).
- In the sandbox: a broken `.factory/settings.json` on `main` stops the
  target's jobs, and the fix lets them move again.
