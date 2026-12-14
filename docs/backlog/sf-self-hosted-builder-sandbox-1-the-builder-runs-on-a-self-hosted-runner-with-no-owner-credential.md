# SF-SELF-HOSTED-BUILDER-SANDBOX-1: a sandbox run shows the builder on a builder-only single-use runner that holds no credential of the owner

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox. It needs the owner: a runner machine of the owner that never runs CI.

> **Open board** | Stage 1: pieces | 25 | **SF-SELF-HOSTED-BUILDER-SANDBOX-1** | **Nobody has measured that the factory's builder works on a builder-only pool of the owner's single-use runners, which never runs CI** |

## What it is

Design section 7, Where builders run by default, host 2: a builder of a
private target may run on a builder-only pool of single-use self-hosted
runners of the owner. The owner decided on 2026-12-14 that a builder never
runs on a runner that runs the target's CI. The pool is the default host
of the Copilot cloud agent of a private target (SF-COPILOT-RUNNER-PROBE-1).
A Claude builder uses it only when the owner chooses it, if the allowance
of Anthropic's cloud is too small. Self-hosted runners use no GitHub Actions minutes
(https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-12-14). GitHub's page says that they "can be persistently
compromised by untrusted code in a workflow", and that a just-in-time
runner performs "at most one job before being automatically removed"
(https://docs.github.com/en/actions/reference/security/secure-use, read
2026-12-14).

The design's rules for the pool: a private target only; it never runs CI;
the runner machine holds no credential of the owner; one-job runners are
preferred. None of this is measured.

## What it must prove

- A run in `factory-sandbox` (private): one job from Ready to a pushed
  branch with the builder of SF-ACTION-BUILDER-1 on a builder-only runner
  of the owner, with nothing pressed. Its push starts CI, and `CI result`
  runs on the head commit.
- No CI job of the sandbox runs on the pool: record the runner of each CI
  job of that run. The pool's labels are in no CI workflow.
- The runner machine holds no `gh` sign-in, no browser session of the
  owner and no key. A check on the machine records it before the run.
- A just-in-time or ephemeral runner: record whether a second job gets a
  clean machine, and what the owner does once to make such a runner.
- The builder's identity on GitHub is the job's token, never the owner's
  user: record the actor of its push and its end record.
- What the run cost: no GitHub Actions minutes, measured on the billing
  page of the account.
- For each check: passed, failed or Not known, with the run and the time.
  The results go into design section 7 with the date.
