# SF-APP-WORDS-1: the app's words gate checks the instruction limit and the other ASD-STE100 rules

**DONE 2026-12-24.** PR: fix/sf-app-words-1-the-words-gate-reads-every-rule. Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-WORDS-1** | 2026-12-24. **Two gates check each sentence of the app and of the module: an instruction has at most 20 words, no passive, no -ing word** |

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

## Done (2026-12-24)

**The rules.** `tests/fixtures/sentence-rules.json` holds them once, with 21
cases. Both gates run every case.

- **An instruction** has at most 20 words, and a description 25. A sentence is
  an instruction when it starts with a verb of the list, also after a condition
  or a label. In the app, each sentence on a button or a link is one too.
- **No passive.** A form of "be" and a past participle. Nine words are states
  and pass after "is" or "are", but not before "by": known, merged, closed,
  stopped, paused, set, built, trusted, signed. Each has its reason.
- **No -ing word.** Eleven exceptions, each with its reason. Two of them
  (Waiting and Running) pass only when the word is the whole text.

**The app's gate** (`tests/js/app-words.test.js`) reads the painted screens as
before, and now every string literal of the page's script and of
`src/app/external/data.js` (`tests/js/_literals.js`). It read 2789 and 114
literals. The acorn parser, run one time by hand, counted the same. The gate
fails below 2300 and 90, and when the scan loses its place.

**The module's gate** (`tests/unit/ModuleWords.Tests.ps1`) is new. It reads every
string with a space in the module's scripts through the PowerShell parser. It
fails below 80 files and 1300 texts. It leaves out `Private/bootstrap` and the
templates.

**The text.** Each sentence that broke a rule has new words: about 25 in the page, and
about 50 in the module. No check, refusal or outcome changed, only words. No
word of the guard changed: its two releaseStop reasons break the -ing rule, and
the words of a guard refusal change only with the owner's scan. The fixture
names those two exact texts, in that one file, with SF-GUARD-WORDS-1. The gate
still refuses each other sentence of the guard that breaks a rule. The
tests, `docs/design.md`, the user guide, the samples, the starter registry and
the demo data that hold a changed sentence follow it. The page now says
"Building now" for "Running now", and "In work" for "Working on" and "Being
worked on".

**Nothing recognises a changed sentence by its old text.** Checked on
2026-12-24, for each sentence that this branch changes in the module and in the
page:

- `GuardRefusalClass.ps1`: it matches the check name, and for two checks the
  text of the guard (the end of a text, and five patterns for the test record).
  The guard folder is the same as on main, so each match still holds. The
  releaseStop row matches the check name only. The change in this file is the
  `why` of two rows, which nothing matches.
- Each sentence with new words against each string of `src` and `tools`, as
  a part, as a pattern and as a wildcard: 46 changed lines against about 4400
  strings. What matched is a word or a pattern for other input (a field, a
  label, a YAML line). None reads a reason, a comment or a report.
- Each part of an old sentence of 16 characters or more, in each tracked file
  outside the backlog: no whole old sentence is left in the code, the app, the
  tests, the templates or the guides.
- The other readers of a reason: `Get-SfNextStep.ps1` compares a reason with
  the one it made in the same run. `WorkerStartOnEvent.ps1` and the boundary
  look for the HTTP code only. The app and the snapshot take off
  "Not known: " only.
- The start record: the reader takes the first line and the line
  `Rules commit:`. Neither changed. The sentence after them is for the worker.
- A status comment from before the change: the reader takes the JSON block, and
  no field is found by the text of the reason. A wait for the owner shows the
  stored reason as it is. For a job whose reason has new words, the coordinator
  compares the whole block and writes the comment one more time.

**What the gates do not reach.**

- An instruction whose verb is not in the list and is not on a control.
- A passive with no form of "be" ("the file changed by the builder").
- A sentence that the module joins at run time with `-join`: each part is read
  alone, so the word limit counts the part.
- The title of an issue or a pull request: it is the target's text. Only the
  refused words are checked there.
- The words of GitHub's own answers, and of a model.

**Found on the way.** The full suite caught one new sentence that was too long
for the 495 characters of a worker script reason. The sentence is shorter.

**With SF-APP-SEARCH-NOT-KNOWN-1 merged in,** the gate refused one new sentence of
the page, "The pull requests could not be read." It now says "The app could not
read the pull requests."

**Mutation checks.** 77 applied, 77 caught: 42 against the app's gate and 35
against the module's gate, in a copy of the repository. Ten of them change the
shared fixture, and each gate caught each one. Four passed at first: a value
as one word, the parts of a tag, a slash in a class of a regular expression,
and a word in a path. Each got a case.

**Looked at** in Chromium with the demo: the Live view and the Versions screen.

**Left for other items:** SF-GUARD-WORDS-1 (new: the words of the two
releaseStop reasons), SF-MODULE-WORDS-1 (new: the words of the bootstrap, of
the starter registry, of the demo data and of the tools), and
SF-GUIDE-IMAGES-1 (the pictures of the user guide show the old words).

**The full suite** ran three times. The first run had 8 failures: tests that
held an old sentence, and the length above. The second run had 7736 passed, 0
failed and 3 skipped. The third run, with the guard as on main and main merged
in, had 8065 passed, 0 failed and 3 skipped.
