# SF-GUIDE-OWNER-TASKS-1: the user guide gives the owner tasks that need a programmer

**OPEN.** Filed 2026-12-03 by SF-README-LOOPS-1. Kind: design and documents.

> **Open board** | Open work | 111 | **SF-GUIDE-OWNER-TASKS-1** | **The user guide tells an owner who is not a programmer to merge `main` into a branch and to fix `main`; the design gives the owner only three decisions in plain words** |

## What is wrong

Design section 3b, "The owner's role", says that the owner does three
things, each in plain words: he says what "done" means, he says yes or no
to a proposed rule, and he answers a judgement question. None of them asks
him to read code or to work with Git.

`docs/user-guide.md` describes what is true on `main` today, and today some
tasks of the owner need a programmer:

- "Merge a job", the table of guard refusals: for `Main merged in:` the
  guide says "Merge `main` into the branch", and for `CI result on main:` it
  says "Fix `main` first".
- "Do Your actions", the table of reasons: "Open the job ticket on GitHub
  and look at its comments" for a status comment that the coordinator
  cannot read.
- A job on a risky path waits for the owner when no security reviewer is on
  (an owner with only GitHub Copilot). Nothing tells the owner what to do
  then, except judge the change.
- "Open a job ticket": intake makes the job ticket (SF-INTAKE-1), but the
  owner sets its labels by hand until the decider sorts it (SF-DECIDER-1).
  A job ticket that the owner opens by hand needs the item file path in
  its text.

SF-README-LOOPS-1 did not change these lines. Each one is true today, and a
guide that hides a task leaves the job stuck.

## What it needs

For each such task, one of two answers, written in `docs/design.md` first:

1. The factory does the task. For example: the coordinator starts a builder
   that merges `main` into the branch (the step table has no such move
   today).
2. The task becomes a judgement question with plain choices and a
   recommendation (SF-JUDGEMENT-QUESTIONS-1).

Then the user guide changes to the new fact.

## What it must prove

- A list in this file of every owner task in `docs/user-guide.md` that
  needs Git, code or a GitHub label set by hand, each with its answer (1 or
  2) and the item that builds it.
- For each task that the factory takes over: the tests and the sandbox run
  of the item that builds it.
- After those items: no line of the user guide tells the owner to run a Git
  command or to read code. A reader who is not a programmer follows the
  guide in the sandbox (SF-GUIDE-SANDBOX-1) and does each task.
