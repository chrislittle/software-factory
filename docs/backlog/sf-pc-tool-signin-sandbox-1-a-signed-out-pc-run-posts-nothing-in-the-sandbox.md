# SF-PC-TOOL-SIGNIN-SANDBOX-1: no sandbox run proves that the PC command posts nothing while the claude command is signed out

**OPEN.** Filed 2026-12-08 by SF-PC-TOOL-SIGNIN-1. Kind: sandbox run, on the PC.

> **Open board** | Stage 1: pieces | 106 | **SF-PC-TOOL-SIGNIN-SANDBOX-1** | **No sandbox run proves that a PC run with the claude command signed out posts nothing on the job ticket** |

## What is wrong

SF-PC-TOOL-SIGNIN-1 made the PC command read `claude auth status --json`
before the claim. Its unit tests mock the read. The answer `loggedIn` false
was measured once, on 2026-12-05, by hand. No run of the command itself has
met a signed-out `claude` command since the check was built. The exit code of
a signed-out answer is not measured; the command does not need it, but the
design says so.

The signed-in path was measured on 2026-12-08 (SF-PC-WORKER-SANDBOX-1, the
third run): the check passed, and the command claimed and started the
builder. The signed-out path is still not measured.

## What to build

Nothing in the code. A run of the command in `factory-sandbox`, on the PC:

1. Sign out the `claude` command on the PC, or use a PC account where it is
   not signed in.
2. Give one job ticket a start record of the Claude Code builder on the PC.
3. Run `Invoke-SfPcWorkerRun -Repository <owner>/factory-sandbox` once.
4. Record the report line, the comments on the job ticket, the worker folder
   root, and the exit code of `claude auth status --json`.
5. Sign in again, run the command once more, and record that it claims and
   starts the builder.

## What it must prove

- With the `claude` command signed out, the run posts no comment on the job
  ticket, makes no worker folder, and its report has the line "The claude
  command on this PC is not signed in. Sign in, and the next run starts the
  builder."
- Signed in again, the next run posts its claim and starts the builder.
- The exit code of a signed-out `claude auth status --json`, recorded in
  design section 7.
