# SF-RISK-LABEL-CASE-1: a risk label in capitals is not read, so a risky job can lose its security pass

**OPEN.** Filed 2026-12-05 by SF-JOB-FACTS-1. Kind: code.

> **Open board** | Open work | 118 | **SF-RISK-LABEL-CASE-1** | **A label Risk:risky in capitals does not make a job risky: routing and the step table read risk: with its case** |

## What is wrong

SF-JOB-FACTS-1 made routing find a `scope:` or `complexity:` label with its
name in any case, so a label in capitals is never missed (design section 4,
The job facts). A `risk:` label still compares with its case in three
places:

- routing: `Get-SfJobRouteFacts`
  (`src/SoftwareFactory/Private/registry/JobRouting.ps1`), `-clike 'risk:*'`;
- the step table: `securityNeeded` in `Get-SfNextStep`
  (`src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`), `-clike 'risk:*'`;
- the app: the risky flag of each job (`src/app/index.html`,
  `startsWith('risk:')`).

A person who writes `Risk:risky` by hand, or a writer that gets the case
wrong, makes a label that no reader sees. The risk rules still read the
Paths line in routing, so a job on a risky path still goes to the PC. But a
job that only the decider raised to risky goes to a cloud builder, and the
step table starts no security reviewer for it. The label is there, so the
owner sees "risky" on GitHub and the factory does not act on it.

The writer of SF-ROUTE-INPUTS-1 will write `risk:risky` with its case, so
this matters for a label from a person, or for a writer with a defect.

## What it must prove

- The design first: section 4 says how a `risk:` label name compares. The
  safe answer is with no case, because a label can only raise the risk.
- Routing, the step table and the app each read a `risk:` label in any case
  as risky. A Pester test for routing and for the step table, and a node
  test for the app, each with `Risk:risky` and `RISK:src`.
- The three readers agree: one fixture in `tests/fixtures/` holds the
  label cases, and the Pester and node tests both read it (AGENTS.md
  section 1, point 7).
- A mutation check for each reader: back to a compare with case, and its
  test fails.
