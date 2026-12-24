# SF-APP-LOCAL-2: Start-SfApp is measured on a Mac and on Ubuntu, stops on Ctrl+C, and ships with its page

**OPEN.** Filed 2026-11-29 by SF-APP-LOCAL-1. Kind: probe and code.

> **Open board** | Open work | 21 | **SF-APP-LOCAL-2** | **Start-SfApp is measured on Windows only, and its Ctrl+C stop is not measured** |

## What it is

SF-APP-LOCAL-1 built `Start-SfApp` (design section 11, The local server) and
measured it on one Windows 11 PC with PowerShell 7.6.10. Three things are
not measured or not built:

- On Windows, the HTTP layer of the system answered some requests before
  Start-SfApp saw them: a path with `..` got HTTP 403 "Forbidden URL" from it.
  A request with another Host reached Start-SfApp, which refused it. On macOS
  and Linux, .NET has its own listener. How it treats the Host, a path with
  `..` and the port is not measured.
- A stop on Ctrl+C runs the `finally` block that closes the listener. A unit
  test proves the close on an error. A live Ctrl+C in a PowerShell window is
  not measured. The stop at the time limit was measured.
- `Start-SfApp` finds the page in `src/app` beside the module in the same
  clone. A module installed from the PowerShell Gallery (the install item)
  has no `src/app` unless the package holds it.

SF-INSTALL-CLEAN-PC-1 installs the module on the same three systems and
records the dialogs; the probe here can run on those PCs in the same session.
The third proof needs SF-GALLERY-PUBLISH-1 (the module on the PowerShell
Gallery).

## What it must prove

- On macOS and on Ubuntu: the live probe of SF-APP-LOCAL-1 (no token, wrong
  Host, a path outside the list, a POST from another Origin, the snapshot)
  gives the same refusals, and the port is closed after the stop.
- On Windows: Ctrl+C in the PowerShell window stops Start-SfApp, the port is
  closed, and no process remains.
- A module installed the way the install item installs it serves the page,
  and a Pester test fails when a file of the fixed list is not in the
  package.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 10 (blocks v1): the one install method cannot ship. The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`), and the manifest has no GUID. The review orders the work: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2.

## Added 2026-12-24 (SF-MODULE-PACKAGE-1)

The package now holds each file that Start-SfApp serves, and
`tests/unit/ModulePackage.Tests.ps1` fails when one is missing. It also
answers a request from the package in a process of its own, with no real
port. The live proof with an installed module stays open.
