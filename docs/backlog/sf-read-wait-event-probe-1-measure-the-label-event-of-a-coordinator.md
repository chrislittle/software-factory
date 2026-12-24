# SF-READ-WAIT-EVENT-PROBE-1: measure who GitHub names on a label event that a coordinator makes

**OPEN.** Filed 2026-12-24 by SF-READ-WAIT-TIME-1. Kind: probe.

> **Open board** | Open work | 90 | **SF-READ-WAIT-EVENT-PROBE-1** | **Nobody has measured what a label event of a coordinator shows, so a wait for failed reads may not end by itself on a real host** |

## What it is

The coordinator ends its own wait for failed reads only when the issue
events show that it set `factory:needs-owner` itself (design section 14.1).
It reads three facts, and two of them are measured on comments only:

- the `actor` and `performed_via_github_app` of a label event that
  `GITHUB_TOKEN` makes in the GitHub Actions workflow, and that a Claude Code
  cloud scheduled task makes;
- the order of the `updated_at` of an edited comment and the `created_at` of
  a label event that comes right after it.

If a fact is not as the code expects, the wait stays, and the owner removes
the label as before. So the unknown fails to the safe side.

## What it must prove

- A probe in `factory-sandbox` on each of the two hosts: edit the status
  comment, add the label, and read both back. The two fields and the two
  times go into design section 14.1 with the date.
- If a fact differs, a fixture with the measured event, and a test of
  `Get-SfReadWaitLabelSetter` that reads it.
- One live end of a read wait on the GitHub Actions host.
