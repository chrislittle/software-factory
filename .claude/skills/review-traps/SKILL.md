---
name: review-traps
description: The kinds of defect that independent reviews found in an earlier project, written as generic kinds with how to spot each - sibling places left with the old words, failure branches that undo a new rule, removals that leave readers, unknown turned into an answer, old evidence, races and locks, guards that reach less than their rule, CI jobs that pass only on the happy path. Use when you review a branch, a pull request or your own finished change here, together with the review-rules skill.
---

# Review traps

Each line is a kind of defect, then how to spot it. The kinds come from the
reviews of an earlier project; they are written here for a factory, where
the thing that can go wrong is a job, a label, a comment or a merge. The
test-writing shapes (tests that cannot fail, mutation checks) are in the
writing-tests skill. Add a new kind here when a review finds one (the
reviewer reports it under NEW TRAP KINDS).

## A changed rule leaves the old words somewhere else

- A changed fact is fixed in the file the diff teaches it in, but a sibling
  keeps the old sentence: `docs/design.md`, the app's text, a status comment
  template, a cloud scheduled task prompt, a skill. Spot: search the whole repository for
  the OLD phrase family and the removed names.
- A removal leaves a sentence, a label or a button that still names the
  removed step. Spot: search src/, schemas/ and docs/ for the exact name.
- A function's help block keeps the old behaviour beside the new contract.
  Spot: read the whole help block of each function whose body changed.
- A schema `description` still describes the old field after the edit.
- A decision table gets a row, or a narrower row, for a new case. An ordinary
  history then fits no row, or the wrong row, while the code is correct. Spot:
  take each ordinary sequence, the ones that worked before too, and read the
  rows word for word. Better: a test that reads the table and holds each row
  to the code for every short sequence.
- A test that holds a table to the code leaves one row out, and checks only
  the count of the unused rows. The answer of that row can then be wrong, and
  the test passes. Spot: change the answer of each row in turn, also the row
  of a failed read, and check that the test fails each time.
- A reworded sentence leaves a negative assertion on the old words ("does not
  say X"). No code prints the old words now, so the test cannot fail. Spot:
  search tests/ for the old words. Make the code print the new sentence in
  the wrong place, and check that the test fails.

## A failure branch undoes the new rule

- A new rule holds on the happy path, but an older catch or failure branch
  still does the old thing (moves the job, starts the worker, merges). Spot:
  read every catch in the same function and ask what each does when the new
  rule applies.
- An in-progress marker (a `factory:building` label, a "starting" comment)
  written before an operation and left set when the operation throws, so a
  later step trusts a marker that nothing backs. Spot: for each in-progress
  write, list every exit (success, refusal, throw) and the state each leaves.
- A one-time record (a claim, a lock, a token) used up, or a "started" line
  written, before the gates that can still refuse. Spot: every remove or
  "done" write comes after the last throw.
- A "done" checkpoint written before follow-up work that only the writer's own
  catch does: a resumed run reads "done" and skips that work.
- An error after a side effect read as "the side effect did not happen": a
  timed-out merge call or label write that GitHub accepted. Spot: in each
  call-then-confirm sequence, list the errors that can come after the call was
  accepted, and check that they lead to an unknown state, not a retry that
  acts twice.
- An `exit` or a `return` in a `finally` that throws away the error in flight,
  so the run blames another part or gives no reason. Spot: for each `finally`
  that ends the script, list every line of its `try` that can throw.

## A removal leaves readers

- A removed path leaves guards that ran only because of that path; the
  replacement route now skips them. Spot: search for the removed value.
- A new field written and never read does not stop a repeat. Spot: search src
  for the field: only the writer and the test use it.
- An endpoint, a cloud scheduled task or a script keeps inputs after its callers stopped
  sending them, and some of them skip a check the main path makes.
- A table turned into rows loses its column headings, so a value stands with
  no name. Spot: for each heading of the old table, find its words beside the
  value in the new rows.

## Data, schemas and generators

- Two open branches take the same next schema version. Spot: search the
  `schemaVersion` const in every open branch.
- Two branches raise the same schema version, and the second one takes the
  next number, but a document still gives the old number beside its field.
  Spot: search the design and every document for each "version N" beside the
  second branch's own field.
- A schema narrowed to one writer: check every writer.
- A field dropped as "legacy" has no entry in `docs/schema-changes.md`.
- A generator that hard-codes a value passes tests that re-read the same
  rule: mutate the value in the generator and regenerate.
- A static AST gate that reads a named argument passes a splatted call, or a
  call through a variable (`& $cmd`).
- A gate reads a block of another file with a pattern that ends early on a
  comment or a blank line, then compares the partial list as the whole. Its
  failure tells the reader to remove a true entry. Spot: plant a comment and
  a blank line in the block; a line the gate cannot read must stop it.
- An AST gate that reads `CommandElements` misses `-Name:value`: the value is
  in `CommandParameterAst.Argument`. Spot: plant the colon form with another
  argument after it.
- A reader keys on a field that no writer writes, and its test passes because
  the test builds the record by hand with that field. Spot: for each field a
  reader takes from a stored document, find the line that writes it.
- A stored sentence that is read back and written again through a writer that
  appends a suffix: the suffix is in the stored text already, so the text
  grows on each pass. Spot: for each writer that adds words to a field, find
  every reader that gives the field back to it. Test the written document,
  not the returned value, over at least two passes.
- A loop reads until the thing it needs is in its table. The table `@{}`
  ignores case, and the check that ends the loop does not. A name that differs
  only in case then takes the place of the other one: the loop has no end, or
  one file has the text of the other. Spot: compare how the table and the
  check compare names, plant two names that differ only in case, and ask for a
  fixed limit of turns that ends in Not known.
- A paged listing read as if one page were the whole set (a GitHub list with
  a next link). Spot: each list call follows the pages, or throws on a next
  page it does not follow.
- A reader of a document that the factory did not write checks a number
  against a schema that bounds it below and not above, then casts it to a
  fixed-width type (`[long]`, `[int]`). A number too big for the type makes
  the reader throw, where its contract says Not known. Spot: for each
  `[long]` or `[int]` cast in a reader, open the schema field: it needs a
  `maximum`, and the cast needs an answer for a value that does not fit.
- Two parsers for one text: a strict check runs before a looser reader, and
  says "clean" when it cannot parse the text. The reader then takes the text
  (a comment, an extra comma, deep nesting) that nothing checked. Spot: read
  the catch of each check that parses, and give it text that only the second
  parser takes.
- A member of a parsed dictionary hidden by its data: `$table.Keys` or
  `$table.Count` gives the value of a field with that name, when the document
  has one. Spot: search for `.Keys` and `.Count` on a hashtable that
  `ConvertFrom-Json -AsHashtable` made, and test a document with that field.
- A .NET pattern that ends in `$` also matches before a line feed at the end
  of the text, so an id with a line feed passes. Spot: each pattern that
  decides if a value is an id or a version ends in `\z`.
- A depth limit on written nesting that a walk through references goes
  around: the reader stops at 40 levels, but a chain of 5000 aliases is 5000
  calls deep and one level in the text. Spot: for each function that calls
  itself, ask what one step follows (a level, or a reference), and run it on a
  long chain. Then ask what the caller does when it throws.
- `@(Get-Summary).Count` after a function changed from a list to a summary:
  always 1. Spot: open the function each counted result comes from.

## Infra, CI and the install

- A deploy script tested only with stand-ins for `az` and `gh`: list each
  field the read-back parses and mark which no sandbox run has seen.
- An infra item with deploy steps and no undo.
- A start-on-demand loop with no answer to "what if it never starts".
- A CI aggregate job proven only on all-green runs: run its logic with
  failure, cancelled, skipped and empty `needs`; everything except `success`
  fails.
- A split of work across CI jobs must use only commit-derived inputs (no
  folder order, hashtable order or culture sort).
- A ruling softened by a late exception: the exception needs its own source
  and a gate that still names it.
- A builder loosens a rule about sources with an exception in its own test, so
  the gate passes on what the rule refuses. Spot: read the rule as the owner
  or the item gave it, and plant a cell or a line that breaks it. The test
  must fail on it.
- A change to where a part runs, or a new trigger, updates `docs/design.md`.

## Unknown turned into an answer

- A failed read stored as `$null`, then a `[bool]` cast or a truthiness test
  reads it as no. Spot: a catch that sets `$null`, and its consumer.
- A `$null` that meant one thing ("no commit") keeps its truthiness test
  after a new flag takes over that meaning, so an empty answer skips the block
  and reads as "nothing there". Spot: when a flag is added, check each old
  `if ($value)`: it asks the flag, and an empty value throws.
- A "could not read" path that gives the same result as "checked and clean":
  CI status not found read as passed, a review not found read as SHIP.
- A "started" line read as proof that the work was done: a tool names a file
  before it reads it, and the read can fail. Spot: find where the tool writes
  the line, and what can fail after it.
- A severity or level filter that drops the tool's own "could not read"
  record, so a file that nobody checked looks clean. Spot: run the tool with
  no filter on a file that it cannot read, and compare.
- A lookup that finds nothing still writes the success state, with a note
  beside it. A note is not a measurement.
- A transient failure kept in a cache as a final answer, while the retry never
  sees it because the call gives back a response for a non-200 status instead
  of a throw. Spot: ask what each cache keeps on 403, 429 or 5xx.
- A partial read stored as a complete total: "at least one page read" stands
  in for "all read".
- A sentence that states an outcome or a count built from a proxy, not from
  the records it talks about ("merged nothing" from an exit code).
- A report is said to name the cause of a failure, but two known causes give
  the same report. Spot: make each cause on purpose, and compare the texts.
- A "too new to say" branch that shares the words of the success branch, so
  Not known becomes "done" in the status. Spot: for each wait, ask what
  confirmed the sentence it writes.
- A "Not set" sentence that says what then happens ("no part makes the merge
  call"), written without the reader's default. Spot: find the field's
  `Default` in its reader, and follow that value to the code that uses it.
- A rule that the design states is told to the owner as a thing the factory
  does ("the factory keeps it off"), while no code enforces or checks it.
  Spot: for each "the factory keeps, blocks or checks", find the line in src/
  that does it. With no such line, tell the owner what to do and that nothing
  checks it.
- A decider answer outside the fixed set read as one of the set. Spot: what
  the parser does with an empty, extra or unknown answer.
- An absolute negative ("nobody can", "there is no way") concluded from one
  setting that is off, with no search for the vendor's other route. Spot: for
  each absolute negative, find the documentation page that rules out every
  route, or name only the route that is off.

## Old evidence, lifetimes and concurrency

- Proof read for one commit and used for another: a CI result, a review
  verdict or a scan record for an older head. Spot: every proof the guard
  reads is keyed by the exact commit id, and the merge call carries it.
- A threshold that counts events over the whole life of a job (rounds,
  failures) beside a reset that only removes a label, so it trips again on
  old evidence.
- A decision about the present built from a search of the whole history ("the
  newest comment that says SHIP"), which crosses rounds. Spot: a
  `Select-Object -Last 1` over a history of several rounds with no round
  boundary.
- A lost update: two writers read, change and write back one shared document
  (the status comment) with no version check.
- An in-flight list whose entries leave only when the call ends, while the
  call has no time limit: one call that never answers blocks every later one.
  Spot: find the limit that ends each call, and test with a call that never
  answers.
- A state cleared in its main display while a timed message still states the
  old value. Spot: list every element that shows the value, and read each one
  right after the clear.
- A lock checked in one direction: one run asks the lock, another acts
  without it. Spot: for each change to a job, which lock it HOLDS, and whether
  every other writer asks that lock.
- A claim that two runs exclude each other because both compute the same free
  name, while something the product invites (a deletion) makes them compute two
  names. Spot: for each name a run computes from what is there, list what can
  change that set between the reads of two runs, and check that a later run
  finds both results.
- An exemption that works only while a process is alive ("a paused factory
  still finishes merges"), while the pause stops every such process.
- A periodic pass that writes the same line on every tick while nothing
  changes.
- A time window checked as a length and never against the clock.
- A wait loop reads the value, makes a slow second check, then tests its limit
  and fails with no new read. The value came in between, so the failure is
  false. Spot: make the value arrive during the second check.
- **A list that a merge made incomplete.** A list in a Done section ("the tests
  that a system skips") was right when it was measured, and a later merge of
  `main` added one more. Spot: after the last merge of `main`, make each such
  list again from the head, and compare the skip counts of the head's CI run.
- A merge of `main` with no text conflict that is still red: the branch changed
  the rule of a shared function, and `main` brings a new caller with a test of
  the old rule. Spot: after each merge of `main`, list every caller of each
  function that the branch changed, and run the test files of those callers.
- A test rewritten to a new rule, whose old assertion was the only one on a
  second line of code. Spot: break each line that the old test held, and check
  that a test still fails.
- A limit, or a "once", counted from comments that others can delete or edit:
  removing the record resets the limit. Spot: delete one record, run again,
  and count the starts.
- A path that must write nothing goes through a shared helper with a write of
  its own (a reset of a counter). The write moves a time that another rule
  reads as evidence. Spot: run each "no write" path with every counter above 0.

- An approval matched by its words and its time, but not by the thing that was
  approved. A new document with the same doubt then inherits the approval of
  the old one. Spot: for each "the owner accepted X", replace X after the
  approval, and stop the run before it writes the new state.
- A value that is written one time and then kept ("the first answer stays") is
  stored with no key for its subject. When the subject changes (the title of a
  job ticket names another item), the old value counts for the new subject, or
  blocks its value. Spot: change the subject after the store, then run each
  reader and each writer that copies the value.
- A compare key comes from a read that can fail. The empty key then means
  "different", and the write deletes good data. Spot: for each caller of the
  compare, make the read of the key fail. "Not read" needs its own answer,
  apart from "read, and different".
- The test model repairs the fault that the test puts in: a removed event comes
  back, or a delay ends on a read of something else. The test passes and proves
  nothing. Spot: check that the fault is still there when the code reads it.

## A guard reaches less, or more, than its rule

- A "way out" test gives the person an action that the real page does not
  offer, such as the removal of a label that is not on the job ticket. The
  test passes, and the person who follows the words stays stopped. Spot:
  build each repair step only from what is on the screen in that state, and
  run the steps of the words one by one, also with one event missing.
- A guard reads the main object only, while later steps act on siblings: it
  checks the pull request but not that main is green, or the branch but not
  the version.
- An undo that clears a value without checking that the factory set it (a
  label the owner set by hand).
- Two classifiers that read one GitHub or Azure status in two ways.
- Two readers of one text that are compared on one field, while the guard
  trusts other fields from the weaker reader. Spot: list each field that the
  guard uses, and which reader gave it.
- An exact comparison in PowerShell (`-ceq`, `-cin`, `-ccontains`) of text from
  outside. It ignores some characters that nobody sees, for example U+200B.
  Spot: run the comparison with U+200B in the passing word (the
  powershell-traps skill). An identifier from outside is the same case: a
  file path, a job name or a branch name that a pull request can choose. Spot:
  add a second file whose name only looks like the trusted one, and see which
  file each reader takes.
- A table keyed by a path from outside, made with `@{}`: it ignores case, so
  the entry of `ci.yml` takes the place of `CI.yml`, and a check reads the
  wrong file. Spot: put two paths that differ only in case through the code,
  the good one last.
- An action that decides "is anybody working on this job" from the stored
  state, while its siblings ask the lock.
- A hand-kept list of steps or labels that leaves out one with the same risk.
  Spot: for each list, ask of every item not in it whether it needs the same
  follow-up.
- A test holds a hand-picked list of lines from a section, while the write-up
  says that the test holds the section. Nothing compares the list with the
  section, so a line that nobody picked can go with every test green. Spot:
  remove each line of the section that is not in the list, and run the test.
- A "complete list" of call sites that leaves one out, because another call
  in the same file is on the list. Spot: run the search again, and match each
  hit by its line, never by its file.
- A "definite sign" that is only a folder name or a path: a check that says
  "this is our repository" because a folder has the right name, so another
  repository with that folder is read as ours. Spot: ask what the sign is in
  a repository that is not ours. The sign must be content that only ours has,
  in the same commit that is then read.
- A tool that lists files with git but copies them from the working tree: a
  tracked link takes in a file from outside, and a change that git is told to
  ignore goes in too. Spot: follow each path from the list to the read. The
  bytes must come from the commit (`cat-file`), with the mode checked.
- A reserved value that only the app refuses, while a direct call at the
  boundary lets it through. A hidden button does not count.
- A file held by a hash of only part of it, so the skipped lines are
  unchecked. Spot: list the lines the hash leaves out, and plant a text on
  each one.
- Two readers put on one shared rule that gives one value two meanings: `$null`
  is "a word I cannot read" to a scan of the code, and "no word" at run time.
  Spot: run the old inputs of each reader through the merged rule, and compare
  the answers with the old rule.
- A rule on repeated keys that runs on some mappings and not on the mapping
  that holds them: a job's own keys, but not the job ids. Spot: list each
  mapping the reader trusts, and plant one key two times in each.
- A stricter reader put on files that it did not read before. One ordinary
  file of the target then stops each merge, and the refusal names no file.
  Spot: give the reader an unrelated file with a common shape, and read the
  words that the owner gets.
- A regular expression that reads tags or quotes out of mixed text loses its
  place on an odd quote or a `<` in a script, and skips what comes after. Spot:
  plant the forbidden tag after a script that holds one unpaired quote.

- A rule demands what the prompt or the agent file forbids: a check wants each
  file read whole, and the prompt allows no command for a file whose name has a
  quote. The job then stops with no way on. Spot: for each thing that a check
  demands, do it with only the commands that the prompt allows, on the oddest
  input that the check takes. Read what each text says about an input that the
  worker cannot handle: the texts must give one answer.
- A repair that proves a stopped step from label names alone, while a newer
  rule trusts the same labels by who set them. Spot: for each rule about who
  may set a label, list each other place that removes or keeps that label by
  its name.

## Words built at run time

The plain-language rules do not read a string the code builds at run time.

- A stored state code, label name or item ID put into a sentence for the
  owner. Spot: search for an interpolated `$state`, `.Status`, label or ID.
- One message chosen by state alone for a state with several causes.
- One sentence shared by two states, and wrong for one of them ("Do this on
  GitHub" beside a merge that is Not known). Spot: for each shared sentence,
  list the states that show it, and read it once for each.
- A reason text written for the values a set had when it was made, not changed
  when a value was added.
- Advice of the install with an option that a new refusal makes impossible
  ("add the job by hand"). Spot: do each option of the advice in a test, and
  give the result to the guard.
- A refusal tells the owner how to rewrite a value, and the rewritten value is
  accepted but means less. Spot: apply the advice to each form of the value
  that worked before, and compare the results.
- A reason that lists several places with no length limit, while its reader
  keeps only whole reasons, so one long reason hides all of them. Spot: give
  the list 200 entries, and one entry with the longest name that the code
  accepts, with a second reason beside it. Then read the words through the
  real reader.
- A sample or a fixture made shorter until a length test passes. The test is
  green, and the defect that it found stays in the product. Spot: read each
  removal from a sample in the diff, and ask which failure it took away.
- A text sends the reader to a second check for the full answer, and that check
  reads another commit (`main`, not the head). Spot: for each such pointer,
  compare the commit that each side reads.
- A guide names a button by its name in the code, not by its text on the
  screen. Spot: search the page for the exact words of each button that a
  guide names.
