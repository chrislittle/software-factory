# SF-CLOUD-WORKER-NOISE-2: count the cloud sessions of one job after the start label fix

**OPEN.** Filed 2026-12-30 by SF-CLOUD-WORKER-NOISE-1. Kind: probe.

> **Open board** | Open work | 161 | **SF-CLOUD-WORKER-NOISE-2** | **Nobody counted the cloud sessions of a job after the start label comes off first** |

## What it is

On 2026-12-30, two rounds of one job in `factory-sandbox-public` started 4
more builder sessions and 3 more reviewer sessions than the job needed.
SF-CLOUD-WORKER-NOISE-1 removes each start label before another label goes on
(design section 7, When the start label comes off). The tests count the
sessions on a model of GitHub. No sandbox run measured the result.

Two causes of one more session remain by design:

- A step that starts the reviewer and the security reviewer writes two start
  labels. The second one starts one more reviewer session.
- A label that is added between a start label and its claim starts one more
  session.

Not verified: that a removal and an add with no time between them reach the
trigger of Claude in that order.

## What it must prove

- With the coordinator as a cloud scheduled task, the count of coordinator runs
  that the removals of start labels start.
- The next job in the sandbox with a FIX FIRST gives a table of label events
  and sessions: each worker start has one session.
- One job with a security reviewer gives the count of sessions of its double
  start. The result is written in design section 7.
- If a count is higher than the design says, the cause is found and filed.
