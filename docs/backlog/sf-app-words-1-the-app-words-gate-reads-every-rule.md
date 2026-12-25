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

**The rules.** `tests/fixtures/sentence-rules.json` holds them once, with 190
cases. Both gates run every case.

- **An instruction** has at most 20 words, and a description 25. A sentence is
  an instruction when it starts with a verb of the list, also after a condition
  or a label. Eighteen names that start with such a verb (Release stop) make a
  description. In the app, each sentence on a button or a link is one too.
- **No passive.** A form of "be" and a past participle. Twelve words are states
  and pass after "is" or "are", but not before "by": known, merged, closed,
  stopped, paused, set, built, proven, output, offset, trusted, signed. Each has
  its reason.
- **No -ing word.** Twenty-one exceptions, each with its reason. Two of them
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
names those two exact texts, in that one file, with SF-GUARD-WORDS-1 (five texts
in two files since the merge of SF-CI-RESULT-STEP-1, see below). The gate
still refuses each other sentence of the guard that breaks a rule. The
tests, `docs/design.md`, the user guide, the samples, the starter registry and
the demo data that hold a changed sentence follow it. The page now says
"Jobs at Build" for "Running now", and "In work" for "Working on" and "Being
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
- A participle that does not end in -ed and is not in the list of the fixture.
  No source makes that list complete. "stuck" and "ground" are not in it: here
  they are an adjective and a noun.
- A participle that a ternary or a call gives: the gate sees a value there.
- An instruction after a condition with commas, when a next part does not start
  with and, or, but, if or when.
- An instruction after "You must" or "Please", and one that starts with a name
  of the fixture ("Open issues ...").
- A passive with a contraction ("It's refused."), and one with a participle after
  a dash ("self-approved").
- An -ing word with a dash on both sides, because an ID looks the same.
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
With SF-MODULE-PACKAGE-1 merged in, the module's gate refused "The factory file
... cannot be found." It now says "The module cannot find the factory file ...".

**Mutation checks.** 280 applied, 280 caught, in review round 1, in a copy of the repository: 86
against the app's gate, 78 against the module's gate, and 116 that each take one
participle out of the list (against the app's gate only). The changes of the
rules in the shared fixture ran against both gates. Four passed at first: a value
as one word, the parts of a tag, a slash in a class of a regular expression,
and a word in a path. Each got a case.

**Looked at** in Chromium with the demo: the Live view and the Versions screen.

**Left for other items:** SF-GUARD-WORDS-1 (new: the words of the two
releaseStop reasons), SF-MODULE-WORDS-1 (new: the words of the bootstrap, of
the starter registry, of the demo data and of the tools), and
SF-GUIDE-IMAGES-1 (the pictures of the user guide show the old words).

**The full suite** ran four times. The first run had 8 failures: tests that
held an old sentence, and the length above. The second run had 7736 passed, 0
failed and 3 skipped. The third run, with the guard as on main and main merged
in, had 8065 passed, 0 failed and 3 skipped. The fourth run, after review
round 1 and with main merged in, had 8355 passed, 0 failed and 3 skipped. One
more run does not count: it read a merge with an open conflict.

**Review round 1** (on 90dcbfb2) said FIX FIRST. What happened to each point:

1. **"The newest read of GitHub was at <time>" could be false.** The value is
   the time when the read started. The page says "The read of GitHub started at
   <time>." Each sentence that this branch changed was then compared with the
   source of its value. These changed again, because the new words said more
   than the code knows, or the old words were already false:
   - "This screen shows the released version ...": the screen is *for* it, and
     the value is Not known yet. The user guide follows.
   - "You did not choose a repository.": the app has no chosen repository.
   - "Building now": the count is the jobs at Build, not the workers that run.
   - "The newest status comment is from": the value is the time of a write.
   - "The example data is from": it has the date.
   - "stops every merge of the factory": the factory does not merge.
   - "The worker starts now.": the worker has a claim.
   - "still run" in the PC run report: the count also holds a worker whose
     state is Not known, so the line now says "1 runs or is Not known", or "2 run
     or are Not known" (review round 2).
   - "No probe verified a call ...": the factory has no verified call.
   - "the head commit has no review verdict": it can have a FIX verdict, so
     the reason says no SHIP verdict. "lacks the review or the CI result" now
     says that the proof is not there.
2. **The list of irregular participles was short and nothing said so.** It has
   116 entries now, and each has a case. A part in front (overwritten, misread)
   counts too.
   The two lines about the model say "the model that the registry names for
   it". Both gates and the fixture state the limit. A builder's brief had an
   instruction of 23 words after two conditions: it is two sentences now.
3. **False alarms closed, each with a case:** read-only and built-in;
   everything, something, anything, thing, sibling, morning, evening, bring,
   warning and pending; the names above; "not proven", which is a word of the
   registry.
4. **Ways past the rules closed, each with a case:** a condition with more
   commas, and "running-job". The rest is in the limits above.
5. **The test of exactTexts** holds with an empty list: it plants its own text.
   Tried with the list empty and the new words of SF-GUARD-WORDS-1 in a copy.

**Review round 2** (on d13ff5a6): the PC run report said "1 run" for a worker
whose state is Not known. The words changed, not the count. Tests: three cases
(one worker that is Not known, one that runs, two that are Not known). The limits
above got four more entries, and "output" and "offset" are states with a case
each. Mutation checks: 7 applied, 7 caught. SF-PC-RUN-COUNT-1 (new) gives Not
known a count apart.

SF-CONTROL-ISSUE-JOBS-1 (at 2fc35490), merged in a copy: both gates refuse no
sentence of it. No gate reads `tools`, so the words of its export tool are not
checked (SF-MODULE-WORDS-1).

**With SF-PC-WORKER-FOLDER-MOVE-1 merged in** (2026-12-25), the module's gate
refused three new sentences. They have new words, and the tests that quote them
follow:

- "Possible causes: the folder was moved or deleted, ..." is two sentences now.
- "The worker was not running." in the PC run report is "The command found no
  worker process that runs."
- "The worker process was not running." of the stop script is "The script found
  no worker process that runs."

**With SF-INTAKE-READY-1 merged in** (2026-12-25), the module's gate refused one
new sentence: "the owner writes its missing scope and complexity labels and
changes its state label to Ready." It is two sentences now, and the tests
that quote it follow.
The first new words asked for each label "that the job does not have". The review
refused them: the labels exclude each other, so an owner could write two scope
labels. The words are now the labels "that the job still needs".

**With SF-CI-RESULT-STEP-1 merged in** (2026-12-25), the module's gate refused
three new texts of `Private/guard/GuardHelpers.ps1`. This branch does not change
the guard, so `exactTexts` names them with SF-GUARD-WORDS-1, five texts now. The
test of the list reads a text with an apostrophe, and it tries each text in a
second file that is not its own.
