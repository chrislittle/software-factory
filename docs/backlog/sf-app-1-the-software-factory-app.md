# SF-APP-1: the Software Factory app reads GitHub and the coordinator health, and shows each job where it is

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 30 | **SF-APP-1** | **The owner has no app yet to watch the factory and act on it** |

## What it is

Design section 11 and design rule 1: the app is only the user interface. It
reads state, shows it, and writes the owner's actions to GitHub (approve,
decide, pause, set a version, send back). Nothing that moves a job runs in it,
and the factory runs the same with the app closed. An HTML artifact, plain
JavaScript, no build step; every `fetch` lives in `src/app/external/` (CLAUDE.md
hard rule 2).

This item is the first slice: the repository picker, the Live view (each job
where it is, the stages that wait for the owner, the side panel with Your
actions, Problems and Activity) and Connections (the health of the
coordinator and each sign-in). The other screens of section 11 get their own
items when this one lands.

## What it must prove

- node tests lift the app's own functions (`tests/js/_harness.js`) and drive
  them with real-shaped job status documents (schema `job-status`).
- A state that could not be read shows "Not known", never a guess (hard rule
  13).
- Every part that opens has Close or Cancel, and Escape (hard rule 10), tested.
- Pointed at `factory-sandbox`, it shows each job where GitHub says it is
  (section 10, stage 1, and stage 4).
- Every word on screen uses real terms only, and none of the rejected words
  (hard rule 9).
