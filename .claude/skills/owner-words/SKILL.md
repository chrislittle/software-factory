---
name: owner-words
description: The words the owner reads - ASD-STE100, real GitHub, Azure and Claude names, the factory's own nouns, and the rejected invented words. Use when you write or review any sentence a person reads - the app's text, a job ticket's status comment, a decider's reason, a tool's message, an error, docs/design.md, a work item or a pull request sentence.
---

# Owner words

CLAUDE.md hard rule 9 is the rule. The owner is not a programmer: he reads the
app, the status comment on each job ticket, and the pull request summaries.

## Before you write a sentence

Ask three questions about the case the sentence describes, and remove the
sentence (do not reword it) when 1 or 3 is no:

1. Can this case happen? A state the step table cannot reach, or a document
   no writer makes, cannot.
2. If yes, what does the factory really do? Read the code; name the screen.
3. Does the sentence tell the owner something to act on, or a fact he needs?

Before you write words for a check, ask whether the check can fail where it
runs. If it cannot, remove the check.

## The ASD-STE100 rules

1. One fact per sentence. One topic per paragraph. At most 6 sentences in a
   paragraph.
2. Subject first. Active voice. Say who does the action: "The guard refuses
   the merge", "The coordinator starts the builder", "You approve the split".
3. Verbs in simple present, simple past or simple future. No -ing words as
   nouns or adjectives. No phrasal verbs ("set up", "carry out", "turn into").
4. One word has one meaning, and one meaning has one word.
5. Length: an instruction at most 20 words; a description at most 25.
6. Instructions are commands: "Approve the design." not "You should approve".
7. Conditions first, in a separate clause: "If CI fails, the job goes back to
   the builder."
8. A vertical list for three or more items, and for steps.
9. No loose verbs for an answer: "GitHub says", "GitHub refuses", "the label
   is not set". No "note that", "in turn", "so that" chains.
10. Facts, not opinions: "Round 3 of 3", not "too many rounds". No narrator
    lines.
11. Keep every placeholder `<...>` and every exact product name exactly.

## Real terms only

- **The factory's own nouns** (from `docs/design.md`): job, job ticket,
  backlog item, item file, work type, step table, guard, decider, coordinator,
  builder, reviewer, security reviewer, cloud scheduled task, round, version, Must, May,
  feature, parent, child item, Your actions, Problems, Activity, In work,
  Not known, Waits for the owner. A new noun goes into `docs/design.md` first.
  `docs/app-names.md` lists each name of the app and the wrong names.
- **The loop terms** (design section 3b, from the source it names): inner
  loop, seam, outer loop, memory loop, verifier, fingerprint, feedback
  source, memory note, proposed rule, judgement question. "Worker agent" is
  the source's name for a worker: write "worker", or builder, reviewer or
  security reviewer. "Coordinating agent" is the source's name for the role
  that the coordinator and the decider fill: write the part that acts.
- **The terms of a factory update** (design section 15): factory version,
  release, change log, release record, pin, move, update job. A file of a
  target "moves" to a schema version by a move.
- **GitHub's names:** issue, pull request, label, comment, branch, commit,
  `main`, GitHub App, installation, workflow, run, job, runner, CI result,
  merge, revert, code scanning alert, release, tag.
- **Azure's names:** Azure Functions, Flex Consumption, Key Vault, managed
  identity, resource group, subscription.
- **Claude's names:** Claude Code, cloud scheduled task (formerly routine),
  Claude Managed Agents, Claude API, Claude Security, the model names as
  Anthropic writes them.
- **GitHub Copilot's names:** Copilot cloud agent (formerly Copilot coding
  agent), Copilot CLI, Copilot code review.
- **A vendor renames a product:** use the new name. Write the old name in
  brackets once in each document where a reader may know only the old name.
  An identifier, a label name, a file name or a JSON key keeps the old name.
- **Rejected words** (the owner rejected each as invented): **belt, inbox,
  numbers, GitHub cloud, Delivery Desk.** Never use them, or a new word of the
  same kind, for a thing that has a real name.

## Name only what the factory does

The factory builds software in a target repository. It never runs what the
target builds. A sentence in this repository names only what the factory
does: jobs, builders, reviews, merges, versions, releases.

- No factory file names a target repository, or a word from a target's
  product, not even as a thing "left out". What is special to a target lives
  in its settings file, in its own repository (design rule 10).
- A software term that sounds like a target's product gets a plainer word: a
  change to a stored document's shape is a "schema change".
- The people who use what a target builds are "the target's users". Never
  give them a role name from one project; the words gate below lists the
  known ones.
- A role is never one tool. Name the role and say that its tool is a choice
  (design section 3a); a choice that no probe measured is "to prove".
- `tests/unit/FactoryWords.Tests.ps1` fails on the known words. A new word of
  the same kind goes into its list, with a planted text in its test.

## Status and reasons

- A stored state code, label name or item ID never goes into a sentence as
  it is. `factory:needs-owner` is "Waits for the owner" on screen.
- A decider's reason is one sentence that says why, from the item: "The item
  changes the GitHub App's permissions, so the owner runs a branch scan."
- A sentence states only what was measured. A count or "nothing" comes from
  the records it talks about, never from an exit code.
- Unknown is said as "Not known", with what could not be read: "CI result:
  Not known. GitHub did not answer."
- Say a limit as a fact: "The limit is 4 PC builders, and 4 run."
