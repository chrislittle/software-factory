# SF-WORKER-OS-ACCOUNT-1: a PC worker runs as the owner's Windows account, so it can reach what that account reaches

**OPEN.** Filed 2026-12-11 by SF-WORKER-ADMIN-TOKEN-1. Kind: design and probe.

> **Open board** | Open work | 121 | **SF-WORKER-OS-ACCOUNT-1** | **A PC worker runs as the owner's Windows account, so it can reach the owner's browser session on GitHub, where the owner is an admin** |

## What it is

SF-WORKER-ADMIN-TOKEN-1 takes the admin rights out of the token that `gh`
uses on the PC (design section 5, The worker's token on the PC). A PC
worker still runs as the owner's Windows account. That account also runs
the owner's browser, which is signed in to GitHub as an admin of the
target. So a worker can try to use that session, or any other credential
of the account. That a worker can use the browser's session is not
measured.

A way to look at: each PC worker runs in its own Windows account, which has
no browser session and holds only the limited token.

## What it must prove

- A sandbox measurement: whether a process of the owner's Windows account
  can make an admin call to GitHub with no `gh` token, for example through
  the browser's stored session. Unknown is its own answer.
- If it can: design section 5 says the way the factory takes, and a
  sandbox run shows a PC worker in that way making no admin call.

## Since 2026-12-14: only for a PC builder

The owner decided on 2026-12-14 that no builder runs on the owner's PC by
default (design section 7, Where builders run by default;
SF-BUILDER-HOST-1). A builder runs on a GitHub-hosted runner, on a
builder-only machine of the owner, or in Anthropic's cloud. So by default no
worker runs as the owner's Windows account. This item applies only to an
owner who turns a PC builder on.
