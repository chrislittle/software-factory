# SF-APP-PAUSE-STATE-1: the app shows whether the factory is paused before the owner acts

**OPEN.** Filed 2026-11-29 by SF-APP-LOCAL-1. Kind: code.

> **Open board** | Open work | 22 | **SF-APP-PAUSE-STATE-1** | **The app does not show whether the factory is paused until the owner pauses or removes the pause** |

## What it is

SF-APP-LOCAL-1 gave the page that `Start-SfApp` serves a Pause part. The
part shows the pause only in the answer to an action: Start-SfApp reads the
control issue after the write, by the merge proof's rule. Before that, the
page does not say if the factory is paused. The app snapshot holds no read
of the control issue's labels and events.

The app snapshot is written by `Read-SfAppSnapshotReads` and
`ConvertTo-SfAppSnapshotEntry`. The pause can come from the same rule as
the merge proof (`Get-SfControlLabelState`), so the app and the guard read it
in one way. That is a schema change of `app-snapshot` (a new field), with
its entry in `docs/schema-changes.md`.

## What it must prove

- The snapshot holds the pause and the release stop as true, false or Not
  known, read by `Get-SfControlLabelState`. A Pester test drives each of the
  three answers, with a mutation check.
- The status bar shows "Paused", "Not paused" or "Pause: Not known". A node
  test drives each one.
- A read of `factory-sandbox` shows the right answer before and after a
  pause and its removal.
