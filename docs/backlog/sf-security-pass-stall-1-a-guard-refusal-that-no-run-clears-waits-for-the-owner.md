# SF-SECURITY-PASS-STALL-1: a guard refusal that no later run clears makes the job wait for the owner

**OPEN.** Filed 2026-11-30 from finding SR-06 of the independent review. Kind: code.

> **Open board** | Stage 1: pieces | 18 | **SF-SECURITY-PASS-STALL-1** | **A job on a risky path with no security pass stands still at CI, and Your actions does not show it** |

## What is wrong

Finding SR-06 of the independent review (a new part). A job that changes a
risky path, with no `risk:` label, reaches CI with no security reviewer. The
guard refuses the merge with "Security pass: the branch changes a risky path,
and no security pass is on record." The step table read every refusal of a
check the guard read as a plain wait (`Get-SfNextStep`, the refuse branch at
CI). The job stood still at CI. Your actions lists only jobs with
`factory:needs-owner`, so it did not show the job, and each run asked the
guard again.

Why no security reviewer starts is SF-ROUTE-RISK-LABEL-1: nothing writes the
`risk:` label. This item makes the stall visible; that item removes its cause.

## What it must prove

- Design section 5 classifies every refusal the step table can meet at CI as
  "clears by itself" or "needs the owner", as a table, and the code holds the
  table as data, not as separate conditions.
- The SR-06 job gets the `factory:needs-owner` label and the guard's reason,
  and the app's Your actions lists it (a Pester test and a node test on one
  fixture).
- A refusal that clears by itself stays a plain wait.
- A kill-resume test at the flag write.
- A mutation of each rule makes a test fail. No guard refusal changes.
