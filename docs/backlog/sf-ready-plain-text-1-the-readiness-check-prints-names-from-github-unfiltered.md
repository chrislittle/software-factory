# SF-READY-PLAIN-TEXT-1: the readiness check prints names from GitHub with no filter for control characters

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-VOUCH-2. Kind: code.

> **Open board** | Open work | 30 | **SF-READY-PLAIN-TEXT-1** | **The readiness check prints a path or an error from GitHub with its control characters** |

## What is wrong

SF-BOOTSTRAP-VOUCH-2 gave the bootstrap one filter for each line that a
person reads (`ConvertTo-SfPlainText`). `Test-SfFactoryReady` reads the same
target and prints some of the same sentences, but its lines do not go through
that filter. `New-SfReadyLine`
(`src/SoftwareFactory/Private/bootstrap/FactoryReady.ps1`) keeps `-Detail` as
it gets it. The detail can hold a workflow path, a login, a branch name or an
error text. Anybody with write access to the target can choose a workflow path.

So a path with an escape character can change the terminal, and a path with
a line break can add a line that looks like a result of the check.

It was not fixed in SF-BOOTSTRAP-VOUCH-2, because another open branch owned
the file.

## What it must prove

- Every `Detail` goes through `ConvertTo-SfPlainText` (test with a control
  character and a line break in a workflow path, in a login and in an error
  text).
- A mutation check: with the filter removed, the tests fail.
