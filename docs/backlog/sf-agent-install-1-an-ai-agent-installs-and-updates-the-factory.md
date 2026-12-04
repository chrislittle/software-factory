# SF-AGENT-INSTALL-1: an AI agent installs and updates the factory from a prompt in the guide

**DONE 2026-12-04.** PR: docs/sf-agent-install-1. Filed 2026-12-03 from an owner question. Kind: design, documents and tools.

> **Open board** | Closed since this list was last checked | 1 | **SF-AGENT-INSTALL-1** | 2026-12-04. **The README and the user guide start with four prompts that the owner copies into Claude Code or GitHub Copilot, and one agent guide says what the agent does and what it asks** |

## What it is

The owner said on 2026-12-03: "the way the guides are written sort of infer
someone installing factory manual. nowadays with claude or GHCP its likely an
AI agent would boostrap a repo, update software factory etc. how are you
designing for that including prompts in the install guide etc?"

The README's Install and Update sections and the user guide give a person
PowerShell commands to run. The owner is not a developer. The usual way will
be an owner who asks Claude Code or GitHub Copilot to do it.

## What it must prove

- docs/design.md says how an agent installs, updates and removes the
  factory. It covers what the agent reads first, what it may do by itself,
  and what it must ask the owner (for example spend, a GitHub App, a
  secret). Every step the agent takes is a tool of the factory with a
  plan-only mode, so the agent shows the plan before it changes anything.
- One agent guide in the repository, read by both Claude Code and GitHub
  Copilot (an AGENTS.md section or a skill, by the AGENTS.md rule that no
  rule lives in a file only one tool reads). It covers bootstrap of a new
  repository, bootstrap of an existing one, update to a new version
  (SF-FACTORY-EVOLVE-1), and a health check (`Test-SfFactoryReady`).
- The README's Install and Update sections start with a prompt the owner
  copies into Claude Code or GitHub Copilot, one for each task. The manual
  commands stay below, for a person who wants them.
- Each prompt is tested in the sandbox: an agent given only the prompt
  installs or updates `factory-sandbox-new` and ends with
  `Test-SfFactoryReady` showing what is left, with nothing guessed.
- The owner's steps that only the owner can do (make a GitHub App, approve
  spend, make a Claude app task) are listed by the agent as plain
  questions, never done for him.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", has a part for this item:
"The hook for an agent that installs or updates". It fixes what the agent
reads first, what it runs, what it does by itself, what it asks the owner
and how it ends. The update itself is an update job
(SF-FACTORY-UPDATE-JOB-1), and the question to the owner is
SF-FACTORY-VERSION-QUESTION-1. This item writes the prompts and the one
agent guide on those points. The README section "Update the factory" has a
"Coming" line that links this item: put the update prompt above its
"Today" part.

## Done (2026-12-04)

**What changed.**

- `docs/design.md` has a new section 16, "An AI agent installs, updates and
  checks the factory". It says the four tasks and the tool of each, where
  the one guide is and why, how the agent gets the factory, what it reads
  first, what it does by itself, what it does after the owner's yes, what
  it asks, what only the owner does, and what it never does. Section 13,
  the hook of section 15 and the table of section 15 name it.
- `docs/agent-guide.md` is the one agent guide. It is a plain document, not
  a skill: the agent runs outside the factory repository, so no rule file
  of the factory is loaded for it. The prompt names the file. AGENTS.md,
  the README and the user guide link it.
- The README sections "Install" and "Update the factory" start with the
  prompts: install into a new repository, install into an existing
  repository, a health check, and the update. Each prompt is written for
  both tools; no run shows it yet. The manual commands stay below, under headings that say who they
  are for. The user guide has the same prompts in a new section 12.
- `docs/owner-actions.md` has two new lines: the sandbox runs, and the
  decision of SF-AGENT-GUIDE-RISKY-PATH-1.

**What "What it must prove" says, point by point.**

- The design section: met. It says that the agent does not remove the
  factory, because no tool does (SF-BOOTSTRAP-REMOVE-1).
- One agent guide for both tools, with the four tasks: met.
- The README starts with one prompt for each task, and the manual commands
  stay: met.
- Each prompt tested in the sandbox: NOT done here. A build session runs no
  agent against GitHub. The runs are SF-AGENT-PROMPT-SANDBOX-1 (Claude
  Code) and SF-AGENT-PROMPT-SANDBOX-COPILOT-1 (GitHub Copilot).
- The owner's steps are plain questions, never done for the owner: met in the
  guide, the design and each prompt. The sandbox runs show if an agent
  obeys.

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1`, the Describe "An AI
agent installs, updates and checks the factory". Tests first: 21 of the new
tests failed before the documents were there.

- The README has the four prompts, and no other.
- Each prompt names the guide and its own task, and the guide has that
  task as a heading. Each script and command that a prompt names is read
  with `Get-Command`, with each parameter that the prompt shows. A choice
  such as `<claude|copilot|both>` is checked against the tool's own values.
  A prompt that can change the target names a run with `-PlanOnly` and the
  wait for the owner's yes. The last line names `Test-SfFactoryReady`.
  Each prompt has the six owner sentences.
- 18 planted defects of a prompt each give exactly one problem.
- Each README section starts with its prompts, and the commands come after.
- The user guide has the same prompts, word for word.
- The guide exists and is linked. Each command that it shows is real. The
  first run of the install tool in a task has `-PlanOnly`. Its links and
  its design headings exist.
- The design has section 16 one time, and each item that it names has one
  item file.
- The heading of the manual commands changed on purpose, to "The commands,
  if you run them yourself". The test of the 12 lines reads the new
  heading.

**Mutation checks.** 45 applied, 45 caught. Each one ran the test file with
a time limit, and the file was restored after it.

- 13 rules of the prompt check, each set to "no problem": the guide is
  named; the guide has the task heading; the task is named; a script is a
  tool of the factory; a named tool exists; a shown parameter belongs to
  its tool; the prompt names a tool; a parameter alone belongs to a named
  tool; a choice fits a tool; a plan-only run is named; only `-PlanOnly`
  counts as one; the wait for the yes; the last line.
- 6 owner sentences, each taken out of the list: money, a setting on
  GitHub, a GitHub App, a secret, a task in the Claude app, no private key.
- 3 rules of the prompt reader: a text block only, a block that closes,
  only blank lines after the label.
- 4 rules of the place check: the prompt is in the section, the commands
  come after it, it is under the first heading, the section is there.
- 19 changes to the documents, each caught by a test of the real file. The
  README: a parameter that the tool does not have, a prompt with no GitHub
  App step, another guide file, a choice that the tool does not accept,
  another last line, prompts under no heading, no row in the documentation
  map, a fifth prompt, the old heading of the commands. The user guide: one
  word of a prompt differs, no link to the guide. The agent guide: a task
  heading with another name, a first run with no `-PlanOnly`, a parameter
  that the command does not have, a link to no file, no link to the design
  section. AGENTS.md: no link. The design: another heading, an item with no
  file.

**Found on the way.**

- A change to the guide or to a prompt is a change to documents, so it gets
  no review and no security pass, but an agent with the owner's sign-in
  follows that text: SF-AGENT-GUIDE-RISKY-PATH-1.
- A module from the PowerShell Gallery has no `docs` folder, so it has no
  guide: a note on SF-MODULE-PACKAGE-1.
- Some of Your actions after an install change the settings file, and no
  tool writes that change. The guide tells the agent to give the owner the
  file, the setting and the value (SF-APP-PROPOSE-CHANGE-1, which was open).

**New items.** SF-AGENT-PROMPT-SANDBOX-1, SF-AGENT-PROMPT-SANDBOX-COPILOT-1,
SF-AGENT-GUIDE-RISKY-PATH-1. Notes with the date on SF-BOOTSTRAP-REMOVE-1,
SF-FACTORY-UPDATE-JOB-1 and SF-MODULE-PACKAGE-1.

**Not verified.** That GitHub Copilot reads a file outside its working
folder when a prompt names it; that an agent which is not on the owner's PC
can do a task. The two sandbox items measure them.

### Fix round 1 (2026-12-04): the findings of the independent review

The review said FIX FIRST: 3 to fix and 5 notes. Each one is fixed.

1. **A claim that nothing measured.** The README, the user guide and design
   section 16 said that each prompt "works" in both tools, and listed what
   the agent does as facts. Now: "Each prompt is written for both tools. No
   run shows it yet." The lists say what each prompt tells the agent. A
   test refuses "prompt works in", and a list line that states what the
   agent does. It asks for "No run shows it yet." exactly while
   SF-AGENT-PROMPT-SANDBOX-1 is open.
2. **Section 15 and section 16 did not agree.** The hook of section 15 said
   that the agent builds the pull request of an update job. Now the hook
   names two agents: the builder of the update job writes the update pull
   request, and the agent of a prompt never does. The hook names the guide
   as the first thing to read, and `tools/Install-SfFactory.ps1 -PlanOnly`.
   A test holds these sentences.
3. **The readiness check before the merge.** The check reads the default
   branch, and the factory files are in the open bootstrap pull request. The
   guide has a new section with a table: Settings file and Work-type
   registry are Missing; Labels, Control issue, Coordinator, Work-type
   scripts and Reviewer identity are Not known. The agent reads if the pull
   request is open, says that it explains these lines, and offers no second
   install. The merge is the first line of "What is left". The scripts line
   is Missing only after the merge. A test runs `Get-SfFactoryReadiness` on
   a target with no factory file and holds the table to its result.
4. **The prompt allowed less than the guide runs.** Each prompt now says:
   "Run only these: the tools of the Software Factory, gh for a read, and
   git in the folder of the Software Factory." The guide has the same list.
   The owner installs a missing tool, not the agent. The rule about the
   factory folder allows the fast-forward pull. A test reads each command
   block of the guide against the allowed set.
5. **"The owner runs no command" was false.** The guide and the design now
   name the three commands that the owner runs. The guide has no pronoun
   for the owner; a test holds that.
6. **The product name.** "GitHub Copilot CLI on your PC" in the README, the
   user guide and the guide. A test refuses the old words.
7. **A mutation that survived.** The test of the plan-only run counted
   "more than 0" tasks. It now counts exactly 2: the install into a new
   repository, and the update.
8. **docs/owner-actions.md.** The blank line after "## Done" is back.

**Mutation checks of this round.** 25 applied, 25 caught.

- The survivor of the review, run again: the update task of the guide loses
  its plan-only command. Caught by the exact count.
- The guide: the first run of the install with no `-PlanOnly`; a pull that
  is not a fast-forward pull; a `gh` command that writes; "Passed" for the
  labels before the merge; no row for the reviewer identity; the merge not
  first in "What is left"; a second install offered; a pronoun for the
  owner; "the owner runs no command".
- The README and the user guide: the old line about the tools in a prompt;
  no "No run shows it yet."; "prompt works in both tools"; "GitHub Copilot
  on your PC"; a list line that states what the agent does.
- The design: the hook says that the agent of a prompt writes the update
  pull request; the hook names the old command.
- The checkers, each rule set to "no problem": the allowed set of commands,
  the rule of the prompt about what the agent may run, the reader of the
  table, and the five rules of the claim check.

### Fix round 2 (2026-12-04): the re-review

1. **The CI result job before the merge.** The guide and design section 16
   said that the line of the CI result job does not depend on the merge. It
   does: the bootstrap adds the job, or a new CI workflow, in the pull
   request. The table of the guide now has the row "CI result job: Missing",
   for a plan that adds the job. The test no longer leaves that line out:
   it holds the row to `Get-SfFactoryReadiness`. Only branch protection is
   left out.
2. **`git switch main`.** The guide said that the one change in the factory
   folder is a fast-forward pull, and it also runs `git switch main`. "What
   you run" and the never-rule now name both commands. A test reads the
   git commands of the blocks and holds both places to them.

Mutation checks of this round: 2 applied, 2 caught. The guide with no row
for the CI result job; "What you run" with no `git switch main`.