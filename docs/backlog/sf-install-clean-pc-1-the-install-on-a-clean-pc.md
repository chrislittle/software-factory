# SF-INSTALL-CLEAN-PC-1: the module installs on a clean Windows 11 PC, a Mac and an Ubuntu PC with no warning

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: probe.

> **Open board** | Stage 1: pieces | 86 | **SF-INSTALL-CLEAN-PC-1** | **Nobody has installed the factory on a clean PC, so the no-warning install is not measured** |

## What it is

Design section 14.6 (decided 2026-11-29 from SF-ARCH-REVIEW-1). The one
install method is the PowerShell Gallery module. The owner's limit is no
security warning on the PC. Two facts are not verified:

- whether a file from the PowerShell Gallery carries the mark of the
  internet zone, so that the `RemoteSigned` policy asks for a signature;
- whether Smart App Control on Windows 11 blocks a module's scripts;
- whether `Install-PSResource` shows its prompt to trust the PowerShell
  Gallery (`-TrustRepository` skips it). Whether that prompt meets the
  owner's limit is the owner's decision (docs/owner-actions.md, action 10).

PowerShell 7 and `gh` come first, each by the PC's own package manager.
Then one command installs the factory.

This item installs PowerShell 7, `gh` and the module on a clean Windows 11
PC, a Mac and an Ubuntu PC, each by its own package manager, then runs
`Test-SfFactoryReady` and `Start-SfApp`. It records every dialog.

It needs SF-GALLERY-PUBLISH-1 (the module on the PowerShell Gallery).

## What it must prove

- On each of the three, every dialog and prompt that shows is written here,
  the PowerShell Gallery's trust prompt too, with a screenshot kept outside
  the repository. The owner then decides whether each one meets his limit.
- The zone mark of an installed module file is read and written here.
- On Windows 11 with Smart App Control on, the module's commands run, or the
  block is written here and the owner decides about signing.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 10 (blocks v1): the one install method cannot ship. The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`), and the manifest has no GUID. The review orders the work: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2.

Question 9: the review recommends one PowerShell Gallery module with `Start-SfApp` on 127.0.0.1, no desktop shell before v1, and no Claude artifact as a second home. It says to decide signing only from the result of this item.

## Added 2026-12-24 (SF-MODULE-PACKAGE-1)

Finding 10 is closed in part: the package holds each file that the module
reads, and the manifest has a module id. The module is not published
(SF-GALLERY-PUBLISH-1), and a first install from the package needs a clone
(SF-PACKAGE-MODULE-COPY-1).
