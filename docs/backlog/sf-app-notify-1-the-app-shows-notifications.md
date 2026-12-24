# SF-APP-NOTIFY-1: the app tells the owner when a job starts to wait for him

**OPEN.** Filed 2026-12-24 by SF-README-STATE-1. Kind: design and code.

> **Open board** | Open work | 144 | **SF-APP-NOTIFY-1** | **The app shows no notification, so the owner learns that a job waits only when he looks** |

## What is wrong

Design section 11 said that the app shows notifications. Nothing in `src/app`
shows one, and no item held the work. SF-README-STATE-1 changed the design to
say so.

## What to decide first

- Which events give a notification: a job that starts to wait for the owner,
  a failed coordinator, or both.
- What sends it. The page can only do it while it is open, and `Start-SfApp`
  stops after 60 minutes.
- If GitHub's own notifications of the job ticket are enough. Then this item
  removes the plan from the design, and builds nothing.

## What it must prove

- The design names each event and what sends the notification, or says that
  the app shows none.
- If the app shows one: a node test shows one notification when a job starts
  to wait, no second one for the same wait at the next read, and none after a
  failed read (CLAUDE.md hard rule 13).
