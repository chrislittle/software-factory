# SF-RELEASE-FLOW-1: a release goes across two repositories, and the Release button waits for every check

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: sandbox run.

> **Open board** | Stage 2: flows | 50 | **SF-RELEASE-FLOW-1** | **No release has gone through the factory yet** |

## What it is

Design section 9: the ten steps from `CI result` on the head of main to the
public publish. The factory checks steps 1, 3, 4 and 5; the owner runs the
release security scan (step 2), presses Release (step 6) and merges the public
pull request (step 9); the rest starts by itself. Merging stops between the
release security scan and the Release press.

## What it must prove

- A full release from `factory-sandbox` to `factory-sandbox-public`.
- The Release button in the app cannot be pressed while a check fails or is
  not known (tests for each check, and for "Not known").
- Merging stops after the release security scan and starts again after the
  Release press (a guard refusal, SF-GUARD-1).
- Every Must item of the version is DONE before the button is on.
