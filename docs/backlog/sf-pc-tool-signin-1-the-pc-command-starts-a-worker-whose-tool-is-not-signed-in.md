# SF-PC-TOOL-SIGNIN-1: the PC command starts a worker whose tool is not signed in, and the job loses a round

**OPEN.** Filed 2026-12-05 by SF-PC-WORKER-SANDBOX-1. Kind: code.

> **Open board** | Stage 1: pieces | 103 | **SF-PC-TOOL-SIGNIN-1** | **A PC builder whose claude command is not signed in fails in seconds, and the job loses a round** |

## What is wrong

Measured in `factory-sandbox` on 2026-12-05 (SF-PC-WORKER-SANDBOX-1, job
ticket 41). The PC command claimed the start record and started the Claude
Code builder. The `claude` command on the PC was not signed in. The worker
wrote one line to `worker.log` and ended with exit code 1:

```
Failed to authenticate: OAuth session expired and could not be refreshed
```

`claude auth status` on the same PC answered `"loggedIn": false`. Nothing
checks the sign-in before the start. So the command posts a claim, makes a
clone and starts a worker that cannot work. 15 minutes later, the next run
reads the worker as ended and writes the end record `failed`. The
coordinator then counts a failed round for a job that nobody worked on.
Three such runs use all three rounds, and the job waits for the owner.

The same is true for `copilot` and the Copilot CLI builder (not measured).

## What to build

- Before the claim, the command asks the tool of the work type whether it
  is signed in, through the boundary folder: `claude auth status` (its JSON
  field `loggedIn`, measured with Claude Code 2.1.319 on 2026-12-05), and
  the matching read of Copilot CLI (to find, with a source).
- Signed out: the command posts no claim and starts nothing. Its report
  says so in one line, for example "The claude command on this PC is not
  signed in. Sign in, and the next run starts the builder."
- A read that fails or cannot be parsed is Not known: the command starts
  nothing and says so (CLAUDE.md hard rule 13).
- `Test-SfFactoryReady` cannot read the owner's PC, so this check lives in
  the command only.

## What it must prove

- A test with the boundary mocked: signed out, the command posts no claim,
  clones nothing and runs no start script; its report has the sign-in line.
- A test: a read that fails gives Not known and no claim.
- A test: signed in, the command starts the worker as before.
- A mutation check for each rule.
- In `factory-sandbox`: with the `claude` command signed out, a run posts
  nothing on the job ticket.
