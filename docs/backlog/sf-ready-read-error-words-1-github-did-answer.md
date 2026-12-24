# SF-READY-READ-ERROR-WORDS-1: the readiness check says that GitHub did not answer when GitHub did answer

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BRANCH-REUSE-1. Kind: code.

> **Open board** | Open work | 30 | **SF-READY-READ-ERROR-WORDS-1** | **When the target cannot be used, each readiness line starts with "GitHub did not answer", also when GitHub answered** |

## What is wrong

When the read of the target stops, `Get-SfFactoryReadiness`
(`src/SoftwareFactory/Private/bootstrap/FactoryReady.ps1`) puts "GitHub did
not answer." before the reason. The read also stops on an answer that it
does not accept: a target that has a new name, a file list that is cut short,
no default branch, a file with no text. For each of these the first sentence
is false. The reason after it is true.

It was not fixed in SF-BOOTSTRAP-BRANCH-REUSE-1: two other open branches
changed the file at that time. That item added one more such reason (a target
with a new name).

## What it must prove

- When the read of the target stops, each line says that the check could not
  read the target, and then gives the reason (test with a renamed target and
  with a failed call).
- The two other places that write "GitHub did not answer." before an error
  text (`Test-SfFactoryReady`, the branch protection and the worker admin
  rights) and the one in `Invoke-SfBootstrap` are checked for the same fault.
- A mutation check: with the old words back, a test fails.
