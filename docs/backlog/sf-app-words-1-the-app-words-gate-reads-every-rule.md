# SF-APP-WORDS-1: the app's words gate checks the instruction limit and the other ASD-STE100 rules

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Open work | 32 | **SF-APP-WORDS-1** | **The app's words gate checks only banned words and the 25-word limit** |

## What it is

CLAUDE.md hard rule 9 and the owner-words skill. SF-APP-1 added a gate over
the app's visible text (`tests/js/app-words.test.js`). It paints every screen
with the app-snapshot sample, a failed read and the live source, and fails on:

- a rejected word or a target product word (`tests/fixtures/factory-words.json`);
- a sentence longer than 25 words.

It does not check:

- the 20-word limit of an instruction: the gate cannot tell an instruction
  from a description. A way to tell them: mark each instruction in the page,
  or treat each button and link text as an instruction;
- active voice, and -ing words used as nouns or adjectives;
- a reason text from GitHub data (a status reason, a reader's reason) that
  the coordinator or a reader wrote: those come from the module, whose own
  words need their own gate;
- a string literal in the page's script that no painted screen reaches: the
  gate reads only what it paints. A scan of every string literal in the
  script would read those too.

## What it must prove

- The gate fails on a planted instruction of 21 words, a planted passive
  sentence and a planted -ing noun, each with its own test.
- The gate reads every string literal of the page's script, and fails on a
  planted literal that no screen paints.
- The gate reads the reasons the module writes (the status comment reasons,
  the readers' reasons), or a separate gate does.
- Each new rule has a mutation check.
