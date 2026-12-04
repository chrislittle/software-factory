# SF-PC-PINNED-RELEASE-1: the owner's PC runs each write to a target in the release that the target names

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1, from its review. Kind: design, code and a measurement on a PC. Waits for the scope freeze to end (design section 14.10), and for releases and the pin (SF-FACTORY-RELEASES-1).

> **Open board** | Open work | 88 | **SF-PC-PINNED-RELEASE-1** | **The owner's PC has one factory module for every target, so its merge command can run another factory version than a target names** |

## What is wrong

Design section 15, A shared part: the factory on the owner's PC. The PC has
one install of the module, and the owner can have many targets. Two targets
can name two releases, and a target that merged an update job names a
newer release than the PC has. Today the merge command runs the one clone
of the PC for each target.

The review of SF-FACTORY-EVOLVE-1 found the trap in the first design: a
check "the PC's module is the release of the pin" stops merging in each
such target until the owner changes the PC, and no change log names that
step. A per-target check never sits on a shared part without a rule for it.

## What to build

The five rules of design section 15, A shared part:

- The command that the owner starts reads only the pin of the target. The
  pin keeps its form in each schema version, so this read needs no other
  field.
- It runs each write to the target (the merge command, each owner action of
  `Start-SfApp`) in the code of the pin's release, in its own process.
- The PC keeps one copy of each release that a target names. A release that
  is missing comes from the PowerShell Gallery at the exact version, or
  from the factory clone at `factoryCommit`, and from no other place. The
  call that gets it lives in the boundary folder (CLAUDE.md hard rule 2).
- A read uses the module that the owner started, and shows Not known for a
  file that it cannot read.
- If the command cannot get the release, it refuses for that target only.

## What it must prove

- The design change in `docs/design.md` first, for each thing that the
  measurements below change.
- A measurement on a PC, written in `docs/progress.md`: an older exact
  version installs beside a newer one, and one process loads the exact
  version that the command names. Design section 15 marks both as not
  verified.
- A Pester test with two targets whose pins differ: each merge call runs
  the release of its own target. The test data has two releases whose
  guards can disagree, so a call in the wrong release fails the test.
- A Pester test: the module that the owner starts is older than the pin,
  and the merge still runs in the release of the pin, with no owner step.
- A Pester test: a release that cannot be got gives a refusal for that
  target, with exactly 0 writes, and a second target still merges. A
  mutation check: the catch changed to "run the PC's own module" fails.
- A Pester test: a release is never taken from a place that the settings
  file or a job names, only from the two fixed places. A mutation check.
- A Pester test: the copy that the command got has the version of the pin,
  and from a clone the commit of the pin. Another version is refused.
- A kill-resume test: the command stops while it gets a release and runs
  again, and no half copy is used.
- This item touches the merge command and code that installs code on the
  PC, so it gets the security pass (AGENTS.md section 5).
