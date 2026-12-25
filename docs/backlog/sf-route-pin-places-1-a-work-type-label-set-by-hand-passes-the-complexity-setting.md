# SF-ROUTE-PIN-PLACES-1: a work type label set by hand passes the complexity setting and the feature rule

**OPEN.** Filed 2026-12-24 by SF-ROUTE-PIN-1. Kind: code.

> **Open board** | Open work | 146 | **SF-ROUTE-PIN-PLACES-1** | **A builder starts for a feature, or for a complex job at a place that the settings do not allow, when a person set the work type label by hand** |

## What it is

Routing reads the `scope:` label and the setting `complexity`. A feature goes
to no builder (design section 4a). A complex job goes only to a place that the
setting allows. Routing runs only for a job with no work type label.

The check of the work type label (design section 7, SF-ROUTE-PIN-1) reads the
needs of the job and the place rule of a risky job. It does not read the
`scope:` label or the setting. So a job at Ready with a work type label set by
hand starts a builder in both cases.

The design says that the owner's label wins over routing. It does not say
whether the label also wins over these two rules. The owner decides that
first.

## What it must prove

- The owner's decision for each of the two rules is in design section 7.
- If a rule holds for a label set by hand: a test shows that the job waits for
  the owner, with a reason that names the rule, and that no builder starts.
- If the label wins: a test shows that the builder starts, and design section 7
  says so.
