# SF-APP-RELOAD-WORDS-1: Start-SfApp tells the owner to reload the page, and a reload does not read the pause

**OPEN.** Filed 2026-12-24 by SF-APP-PAUSE-STATE-1. Kind: code.

> **Open board** | Open work | 146 | **SF-APP-RELOAD-WORDS-1** | **After an action with no clear result, Start-SfApp says "Reload the page to read GitHub again", but a reload does not read the pause** |

## What is wrong

Three answers to an owner action say "Reload the page to read GitHub again."
Each one comes when the pause is Not known, or not what the owner asked for:

- `src/SoftwareFactory/Private/app/AppOwnerAction.ps1`: GitHub did not
  confirm the write.
- The same file: the read after the write does not give what the owner asked
  for.
- `src/SoftwareFactory/Private/app/AppServerRequest.ps1`: Start-SfApp stopped
  the action at its time limit.

A reload reads the app snapshot. The snapshot does not hold the pause
(SF-APP-PAUSE-STATE-1). So the owner reloads the page, and the bar says
"Pause: Not known". The sentence sends the owner to a step that cannot help.

The sentence must name a step that works today. The owner can look at the
label `factory:paused` on the control issue on GitHub, or choose the action
again. SF-APP-PAUSE-STATE-1 can make the old sentence true, but the scope
freeze stops that part (`docs/design.md` section 14.10).

## What it must prove

- A Pester test drives each of the three answers. No answer says that a
  reload reads the pause while the snapshot does not hold it.
- Each answer names a step that shows the pause, and says that the write can
  have happened where that is so.
- A mutation that puts the old sentence back in one of the three places makes
  a test fail.
