# SF-CLOUD-PROXY-RECHECK-1: only Anthropic's proxy stops a cloud builder from changing the target's settings, and nothing checks that it still does

**OPEN.** Filed 2026-12-15 by SF-ACTION-BUILDER-SANDBOX-1 (probe 6). Kind: probe and release step.

> **Open board** | Open work | 131 | **SF-CLOUD-PROXY-RECHECK-1** | **A cloud builder cannot change the target's rules or secrets only because Anthropic's proxy refuses it, and a later change of the proxy would go unseen** |

## What is wrong

Probe 6 of SF-ACTION-BUILDER-SANDBOX-1 (2026-12-15) showed that a Claude
cloud session cannot change a ruleset, an environment, a secret, a
repository setting, the Actions permissions or a webhook. Each refusal came
from Anthropic's proxy, with its own message. The session acted with the
owner's account, which has admin rights. So the protection is a rule of
Anthropic's proxy, not a GitHub permission. Anthropic can change the proxy,
and cloud scheduled tasks are a research preview. The factory now sends
risky jobs to the cloud builder on the strength of this result
(SF-ROUTE-BUILDER-HOST-1).

## What it must prove

- The probe prompt of 2026-12-15 is kept in the repository as a fixed
  text (for example in `src/routines/`), with its expected answers.
- The release steps of the factory (design section 15) run the probe once
  in a public sandbox before each release, and record each answer with the
  date.
- A probe call that is not refused stops the release, removes what the
  call made, and goes to the owner. A probe that could not run is Not
  known, and the release waits for the owner.
- Design section 7, Host 3, says the date of the last passed probe.
