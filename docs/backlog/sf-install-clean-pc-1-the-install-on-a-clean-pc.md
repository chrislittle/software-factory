# SF-INSTALL-CLEAN-PC-1: the module installs on a clean Windows 11 PC, a Mac and an Ubuntu PC with no warning

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: probe.

> **Open board** | Stage 1: pieces | 41 | **SF-INSTALL-CLEAN-PC-1** | **Nobody has installed the factory on a clean PC, so the no-warning install is not measured** |

## What it is

Design section 14.6 (decided 2026-11-29 from SF-ARCH-REVIEW-1). The one
install method is the PowerShell Gallery module. The owner's limit is no
security warning on the PC. Two facts are not verified:

- whether a file from the PowerShell Gallery carries the mark of the
  internet zone, so that the `RemoteSigned` policy asks for a signature;
- whether Smart App Control on Windows 11 blocks a module's scripts.

This item installs PowerShell 7, `gh` and the module on a clean Windows 11
PC, a Mac and an Ubuntu PC, each by its own package manager, then runs
`Test-SfFactoryReady` and `Start-SfApp`. It records every dialog.

It needs SF-GALLERY-PUBLISH-1 (the module on the PowerShell Gallery).

## What it must prove

- On each of the three, no dialog shows except the package manager's own.
  Each dialog that shows is written here with a screenshot kept outside the
  repository.
- The zone mark of an installed module file is read and written here.
- On Windows 11 with Smart App Control on, the module's commands run, or the
  block is written here and the owner decides about signing.
