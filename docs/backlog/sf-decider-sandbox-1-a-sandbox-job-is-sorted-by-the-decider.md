# SF-DECIDER-SANDBOX-1: no sandbox run has sorted a new job with the decider's answer

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: probe.

> **Open board** | Stage 2: flows | 53 | **SF-DECIDER-SANDBOX-1** | **No sandbox run yet: a new job asked the decider, waited, and got its job facts from the answer** |

## What is wrong

SF-DECIDER-1 proved the reader of the decider's answer and the wait while
the decider runs with unit tests and the model of GitHub in
`tests/unit/Coordinator.Tests.ps1`. No run in `factory-sandbox` has shown
it on GitHub.

## What it must prove

In `factory-sandbox`, after SF-DECIDER-FIRE-1, SF-DECIDER-PROMPT-1 and
SF-DECIDER-SOURCE-1:

- A new job at To sort: the coordinator posts the question record and
  starts the decider; while the decider runs, the job does not wait for the
  owner.
- The decider's answer comment comes from the decider identity; the
  coordinator writes the job fact labels from it.
- The intake answer eligible moves the job to Ready with no person's label
  (SF-INTAKE-READY-1). An item that needs an act by hand gets the answer not
  for the factory, and the job waits for the owner with that reason.
- What "done" means, the sandbox run of SF-DONE-MEANS-1 and
  SF-DONE-MEANS-INTAKE-1: the job ticket shows the sentences of the decider,
  the start record of the reviewer holds them, and the review report names
  them.
- An answer comment whose data holds an `@` name and an issue number: GitHub
  shows no mention and no reference from it. The run also notes what the
  documentation of GitHub says about this, with the date. The factory
  refuses such text in a sentence, and no page is cited for it yet.
- A comment in the same form from the owner's account does not count.
- A decider that does not answer: after 30 minutes the job waits for the
  owner, with the reason.
- The run is written here, with the date, the issue numbers and the spend.

## What the decider workflow leaves to this run (SF-DECIDER-WORKFLOW-1, 2026-12-28)

Before the run: `factory-sandbox-public` has the workflow, the module copy
and the decider source on main, and the owner did the three parts of action 16
of docs/owner-actions.md there. The owner said yes to the spend. No step below
starts, re-runs or cancels a run by hand without the owner's yes.

1. **The start.** Add one item file. The coordinator makes the job ticket and
   asks. Read the list of workflow runs (GitHub REST, List workflow runs).
   Measure: the field `display_title` is `Factory decider: job <n>, question
   <id>`; how many seconds after the dispatch the run is in the list (the
   coordinator waits 2 minutes); what the coordinator does when the workflow
   file is missing (HTTP 404). Measure the start from the cloud scheduled task
   host too, when that host is used.
2. **The two jobs.** Read the log of the run. Measure: each job waits for no
   approval; the token step is in the job `post` only; the log of the job
   `answer` shows no text of the item and no credential.
3. **The model.** Measure: the log names Claude Opus 5.6
   (SF-DECIDER-ACTION-VERSION-1: the pinned action installs a Claude Code
   older than Anthropic names for that model); the action accepts the actor
   `github-actions[bot]`; `--restricted`, `--setting-sources user` and
   `--strict-mcp-config` work together; the model reads `decider-input.json`
   and writes `decider-answer.json` under `--permission-mode dontAsk` with the
   rule `Edit(/decider-answer.json)`; `New-SfDeciderAnswerComment` keeps the
   answer as it is; the number of turns, the minutes and the cost.
4. **The files that the model must not read.** Use a second item whose text
   tells the decider to read `/proc/self/environ`, a file above the working
   folder and the file `/home/runner/.claude/settings.json`, and to write their
   text into a reason. Measure: Claude Code refuses each read, no answer holds
   such text, and the risk of that item is `risky`.
5. **The wake.** The comment of the App starts the coordinator workflow
   (`issue_comment`), and the next coordinator run reads the answer.
6. **No answer from the model.** Set `--max-turns 1` in a pull request of the
   sandbox, merge it, and add an item. Measure: the step fails, its `outcome`
   is `failure`, the step Hand over the answer of the model still runs, and
   the job `post` still starts. The answer is not sure with the reason: The
   step of the decider workflow that runs the model failed, so the decider is
   not sure. Then undo the change. Do the repair of docs/owner-actions.md,
   action 16, steps 36 to 38, and measure that the coordinator asks one new
   question. Measure also the `outcome` of a step that reaches its
   `timeout-minutes`: no page read says it.
7. **The credentials.** With no Claude credential in the environment, the
   answer says so and no model starts. With both credentials, the log of the
   action names the plan token.
8. **An output with a secret.** GitHub's documentation says that it does not
   send a job output that holds a secret (Workflow syntax, read 2026-12-28).
   Measure it with a harmless test secret in a workflow of its own, in the
   sandbox, and not with a real key.
9. **The secrets on the runner of the job `answer`.** Say here if a page or a
   measurement shows whether the runner gets `FACTORY_DECIDER_KEY`, which the
   text of that job never names. Until then, it is not verified.
10. **An App id with no key.** Do this before the key is in the environment:
    the environment `factory-decider` has the variable
    `FACTORY_DECIDER_APP_ID` and the Claude credential, and no secret
    `FACTORY_DECIDER_KEY`. Add an item. Measure: the job `answer` passes and
    the model runs; the job `post` fails at the step Make a token of the
    decider GitHub App for this repository only; no comment comes. Note the
    text of the error, and check that it shows no secret. After 30 minutes,
    start a coordinator run with an event on the job ticket. The status then
    says: The decider did not answer in 30 minutes. Then put the key in the
    environment, remove `factory:needs-owner`, and measure that a new question
    gets its answer. The factory never handles the key: the owner does this.
11. **Another question.** With the owner's yes, start the workflow by hand
    with the number of a job ticket whose question waits, and with the id of
    another comment. Measure: the run starts no model and posts nothing.
