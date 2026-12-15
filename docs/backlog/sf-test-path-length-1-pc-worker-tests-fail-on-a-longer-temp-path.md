# SF-TEST-PATH-LENGTH-1: the PC worker start tests fail when the temporary folder path is longer

**OPEN.** Filed 2026-12-14 by SF-TEST-PARALLEL-1. Kind: tests.

> **Open board** | Open work | 25 | **SF-TEST-PATH-LENGTH-1** | **43 PC worker start tests fail when the temporary folder path is 29 characters longer: the clone path passes the limit of 160** |

## What it is

`tests/unit/PcWorkerStart.Tests.ps1` puts the root of the PC workers
(`SF_PC_WORKER_ROOT`) in Pester's TestDrive. The TestDrive is in the
temporary folder of the user who runs the tests. So the length of the clone
path in each test depends on the length of that folder path.

The factory refuses a clone path longer than 160 characters. On the PC that
measured it on 2026-12-14, the clone path in these tests is 149 characters.
SF-TEST-PARALLEL-1 first gave each group of tests a temporary folder of its
own, 29 characters deeper. The clone path became 178 characters, and 43
tests failed with "The path of the clone is 178 characters long, and the
limit is 160". SF-TEST-PARALLEL-1 removed the folder of its own.

A user whose temporary folder path is 12 or more characters longer gets the
same failures today. That is a fault of the tests, not of the factory.

## What it must prove

- The PC worker start tests pass when the temporary folder path is 40
  characters longer than on the PC that measured it: a test runs them with
  a deeper TMP and TEMP, or the tests use a worker root whose length does
  not depend on the temporary folder.
- The test of the path limit (`'r' * 160`) still fails the start for the
  right reason.
