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
- The foot of the list shows "Paused", "Not paused" or "Pause: Not known". A node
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

The build found one more: two actions ran at the same time. The bar showed
the answer of the open part, while the other write could still change the
pause.

**What changed**, in `src/app/index.html`:

- From the click to the answer, the bar says Not known. If the part closes
  before the answer, the bar stays Not known. The late answer shows no
  message, as before.
- When two actions ran at the same time, the bar, the part and the message say
  Not known, in any order of the answers. The part says why. The next action
  that runs alone shows its answer again.
- When the owner applies a repository or source in the picker, the pause
  becomes Not known. This is also so for the same repository.
- As a precaution, an answer goes on the bar only when Start-SfApp is the
  source. No mouse or keyboard route to the other case is known.
- An action with no answer counts as running for 250 seconds, then no more.
- The message at the bottom closes when an action starts or a choice is
  applied.
- An action that stops with an error leaves Not known, and does not stop the
  next action from showing its answer.
- The demo keeps its own pause: it is the state of the page itself.

**Tests.** `tests/js/app-pause-state.test.js` has 12 tests. They drive the
page's own handlers and read the bar that the page paints. In the first round
7 of 8 failed on the old code; the eighth holds the demo, which was right
before. The fix round added 4, and each failed before the fix. In
`app-server.test.js`, two older tests got `source` and the new field `writes`
in their page state, and a stand-in for `closePart`. One older test of
`app-demo.test.js` got `source`.

**Mutation checks of the first round.** 13 applied, 13 caught:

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

**Independent review of commit 0cbcf5f: FIX FIRST.** What it found, and what
was done:

- `sendOwnerAction` has no time limit (SF-APP-ACTION-LIMIT-1). One write that
  never answered made each later answer Not known until a reload. Fixed: an
  older write counts for 250 seconds. The number comes from the code of
  Start-SfApp: one request at a time, at most 3 seconds for the body and 120
  for the work, for the write and one request before it. A test reads both
  limits from that code. The words now say "Wait 5 minutes", which is not
  less than the limit.
- The message at the bottom kept "The pause: On." for up to 8 seconds, while
  the bar said Not known. Fixed: it closes at both places, and only the open
  part takes the focus.
- Four sentences of this file and the documents were not exact. Corrected.
- "Reload the page to read GitHub again" is not true for the pause. Filed as
  SF-APP-RELOAD-WORDS-1.
- Two new kinds of defect are in the review-traps skill.

**Mutation checks of the fix round.** 8 new, 8 applied, 8 caught:

1. An old write counts for ever.
2. No older write counts.
3. The limit is one millisecond late.
4. The limit covers one request only.
5. The words say 2 minutes.
6. An action keeps the old message.
7. A choice keeps the old message.
8. The message is cleared, but stays in the list of open parts.

The 13 of the first round ran again on the new code: 13 applied, 13 caught.

**Independent review of commit 517babe: FIX FIRST, one sentence.** The user
guide named a button "Apply" that is not on the screen. It now names the
button "Show this repository". The new kind of defect is in the review-traps
skill. The code had no finding.

## What waits, and why

Decided 2026-12-24 by the session that coordinates the work, from the scope
freeze (`docs/design.md` section 14.10). The read of the pause and the release
stop into the app snapshot is new scope: a new field, a new schema version and
a new display. Until an action runs, the bar says "Pause: Not known", which is
true. So the missing read is not a defect, and it waits until SF-FLOWS-1
records its run. The rest is:

- The read, the schema change and the bar of "What it must prove", with the
  sandbox proof.
- The bar gives no time for the pause it read. A change of the label outside
  the page (on GitHub, or in another tab) shows only after the next action.

One sentence of Start-SfApp about the pause is a defect today. It has its own
item: SF-APP-RELOAD-WORDS-1.

## Note (2026-12-31, SF-APP-ONE-JOB-1)

The page of `Start-SfApp` now reads again by itself, but the read does not hold
the pause. So the bar shows beside the pause when the app read it.
