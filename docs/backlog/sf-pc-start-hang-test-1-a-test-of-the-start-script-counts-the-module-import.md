# SF-PC-START-HANG-TEST-1: a test for a hang also counts the import of the module, and fails on a busy machine

**OPEN.** Filed 2026-12-24 by SF-PC-SESSION-VARIABLE-FLAKE-1. Kind: tests.

> **Open board** | Open work | 148 | **SF-PC-START-HANG-TEST-1** | **A test for a hang of the PC start script fails on a busy machine, because its time holds the import of the module** |

## What is wrong

The test "the run of a start script ends while the worker it started still
runs" (`tests/unit/PcWorkerScript.Tests.ps1`) checks that the run takes less
than 40 seconds. The worker sleeps 60 seconds, so a longer run means that the
script waited for the worker. But the script also imports the module, and
that time counts too.

Measured on Linux on 2026-12-24, 4 processors:

- The test failed in a full run with 6 groups: 58.0 seconds, load about 25.
  A loop of measured worker starts ran beside it.
- The same script, four times with no full run beside it (load 16 to 25,
  falling): the import took 9.7 to 11.4 seconds. The start of the worker took
  0.1 seconds, and the end took 0.1 to 0.2 seconds.
- With 24 busy loops beside it, once: the import took 92.2 seconds, and the end
  took 0.2 seconds.

So the run did not hang. The time went on the import.

## What it must prove

- The test measures from the start of the worker to the end of the run, so
  the import does not count.
- A run that waits for the worker still fails the test: a mutation shows it.
- The test "the script runner reads the answer when the script ends", which has
  a limit of 30 seconds, is checked for the same fault.
