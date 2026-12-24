# SF-APP-PAUSE-STATE-1: the app shows whether the factory is paused before the owner acts

**OPEN.** Filed 2026-11-29 by SF-APP-LOCAL-1. Kind: code.

> **Open board** | Open work | 22 | **SF-APP-PAUSE-STATE-1** | **The app does not show whether the factory is paused until the owner pauses or removes the pause. The bar no longer shows an old answer (fixed 2026-12-24). The read of the pause waits for the end of the scope freeze** |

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

None of these three is proven. They belong to the part that waits (below).

- The snapshot holds the pause and the release stop as true, false or Not
  known, read by `Get-SfControlLabelState`. A Pester test drives each of the
  three answers, with a mutation check.
- The status bar shows "Paused", "Not paused" or "Pause: Not known". A node
  test drives each one.
- A read of `factory-sandbox` shows the right answer before and after a
  pause and its removal. This sandbox proof was not run.

## The old answer in the status bar: fixed 2026-12-24

The item stays open. Branch:
`fix/sf-app-pause-state-1-the-app-shows-the-pause`.

**What was wrong.** The status bar showed an old answer as the present pause
(CLAUDE.md hard rule 13). Two cases were measured on `main` with the page's
own functions:

- The bar said "Pause: Off". The owner clicked Pause the factory and closed
  the part before the answer. The answer said that the pause was on. The bar
  still said "Pause: Off".
- The bar said "Pause: On" for one repository. The owner chose another
  repository or source. The bar still said "Pause: On".

The build found two more:

- Two actions ran at the same time. The bar showed the answer of the open
  part, while the other write could still change the pause.
- An answer of Start-SfApp came after the owner chose another source. The bar
  showed the pause on that other source.

**What changed**, in `src/app/index.html`:

- From the click to the answer, the bar says Not known. If the part closes
  before the answer, the bar stays Not known. The late answer shows no
  message, as before.
- When two actions ran at the same time, the bar, the part and the message say
  Not known, in any order of the answers. The part says why. The next action
  that runs alone shows its answer again.
- Another choice of repository or source sets the pause to Not known. An
  answer goes on the bar only when Start-SfApp is the source.
- An action that stops with an error leaves Not known, and does not stop the
  next action from showing its answer.
- The demo keeps its own pause: it is the state of the page itself.

**Tests.** `tests/js/app-pause-state.test.js` has 8 tests. They drive the
page's own handlers and read the bar that the page paints. 7 of them failed
on the old code. The eighth holds the demo, which was right before. Three
older tests got the two fields that the page state now always has.

**Mutation checks.** 13 applied, 13 caught:

1. The old pause stays while a write runs.
2. The click clears the demo pause too.
3. The click does not paint the bar.
4. A new write ignores one that still runs.
5. A write that ended stays in the list of writes.
6. The list is cleaned only after a write with no error.
7. The rule for two writes is off.
8. An answer goes on the bar for any source.
9. The demo pause does not come from its answer.
10. The message takes the pause of the bar, not of the answer.
11. A new choice of repository keeps the pause.
12. A new choice clears the demo pause.
13. A late answer goes on the bar.

A first round had one more rule, a mark on the older of two writes. Its
mutation changed no result, because the answer of a closed part is always
dropped. So the rule was removed.

## What waits, and why

Decided 2026-12-24 by the session that coordinates the work, from the scope
freeze (`docs/design.md` section 14.10). The read of the pause and the release
stop into the app snapshot is new scope: a new field, a new schema version and
a new display. Until an action runs, the bar says "Pause: Not known", which is
true. So the rest is not a defect, and it waits until SF-FLOWS-1 records its
run. The rest is:

- The read, the schema change and the bar of "What it must prove", with the
  sandbox proof.
- The bar gives no time for the pause it read. A change of the label outside
  the page (on GitHub, or in another tab) shows only after the next action.
- An answer that is Not known can say "Reload the page to read GitHub again."
  A reload does not read the pause today. The read makes that sentence true.
