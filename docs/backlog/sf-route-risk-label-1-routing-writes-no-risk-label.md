# SF-ROUTE-RISK-LABEL-1: routing finds a risky path, but nothing writes a risk label, so no security reviewer starts

**OPEN.** Filed 2026-11-29 by SF-ROUTE-1. Kind: code.

> **Open board** | Stage 1: pieces | 17 | **SF-ROUTE-RISK-LABEL-1** | **A job on a risky path gets no security reviewer: nothing writes its risk label** |

## What is wrong

The step table starts the security reviewer only when the job ticket has a
`risk:<path>` label (`Get-SfNextStep`, `securityNeeded`). Design section 4
lists the label, and `Get-SfFactoryLabel` says "the step that first needs one"
makes it. No step makes it.

SF-ROUTE-1 classifies the item's Paths line with main's risky paths
(`Test-SfRiskyPath`) and sends the job to a PC builder, but it writes only the
`worker:<type>` label. So a job on a risky path reaches Review with the
reviewer alone. The guard reads the real changed files at the merge and
refuses the merge with no security pass: the job then waits, and the step
table never starts the security reviewer it needs.

## What it must prove

- A design decision first (design sections 4 and 5): which step writes the
  `risk:<path>` label (routing at Ready, or the Building to Review step from
  the branch's changed files), and its name form.
- A test: a job whose item names a risky path gets the label, and the step
  table starts the security reviewer at Review.
- A test: a job whose branch changes a risky path that the item did not name
  still gets the security reviewer before the guard runs.
- A kill-resume test at the label write; a mutation of each rule.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: the security reviewer starts only when a `risk:` label is set, and no code writes it. The stall that follows is SF-SECURITY-PASS-STALL-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Changed 2026-12-05 (SF-JOB-FACTS-1)

Design section 4 (The job facts) now names the risk label: `risk:risky`.
The coordinator writes it at intake when the risk rules or the decider say
risky (SF-ROUTE-INPUTS-1), and the bootstrap makes the label. Any `risk:`
label still makes a job risky. A job whose branch changes a risky path that
the item did not name still needs the label from this item.
