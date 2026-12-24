# SF-STATUS-NO-ITEM-1: a job ticket whose title gives no item ID waits for the owner with no reason the owner can read

**DONE 2026-12-24.** PR: fix/sf-status-no-item-1-the-owner-sees-the-reason. Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STATUS-NO-ITEM-1** | 2026-12-24. **If the title of a job ticket has no item ID, one comment and the app tell the owner why the job waits.** |

## What it is

The coordinator reads the backlog item ID from the job ticket's title
(`<ITEM-ID>: <words>`, SF-COORDINATOR-1). The job-status schema requires the
item ID, so with no ID the status document cannot be written. The step
table then makes the job wait for the owner (the needs-owner label), but no
status comment says why: the owner sees the label and no reason.

The reason has to reach the owner some other way: for example a plain
comment from the coordinator, or the item ID read from the issue text that
names the item file (design section 4).

## What it must prove

- A Pester test: a job ticket with no item ID in its title gets a sentence
  the owner reads, "Not known: the job ticket names no backlog item.", and
  no worker starts.
- A mutation of the new rule makes that test fail.

## Done (2026-12-24)

The cause was still there: with no item ID the schema refuses the status
document, and the job got only the label `factory:needs-owner`.

- The coordinator writes one plain comment on the job ticket, with the
  sentence of this item and the two steps of the owner. Then it sets the
  label. The text is fixed and holds no text from the title. Design section 4,
  A title with no item ID, has the rules and the choice against a new schema
  version.
- The comment is found by its mark, from a coordinator source only. No run
  writes a second one: after a stop, after a lost answer, and when GitHub
  counts the comment and does not list it yet.
- No worker starts, and the coordinator asks no decider.
- After the owner corrects the title and removes the label, the job goes on.
  The comment stays, and its text says when it no longer applies.
- An empty title, or a job ticket that was not read, is a failed read.
- The app gives the same sentence in Your actions and in the job panel, from
  the title.

**Tests.** `Coordinator.Tests.ps1` (both lock choices, a stop before each
write, a lost answer, a late list, a refusal, the corrected title),
`StepTable.Tests.ps1`, `tests/js/app.test.js`, and the shared fixture
`tests/fixtures/job-ticket-titles.json`. One app test got a title with an
item ID, because a title with none is now a reason of its own.

**Mutation checks.** 34 applied, 34 caught: 29 in the module and 5 in the app.
They cover the order of the comment and the label, the comment and the label
when each is there already, the trusted author, the mark, the count and its
10 minutes, each row of the step table, the empty title, the 4xx answer, the
lost answer, the second POST in one run, and the rule of the app.

**Full suite** (2026-12-24, with main merged in): 7895 passed, 0 failed, 3
skipped, and all 11 node test files passed.

**Left out.** No sandbox run was made. SF-NO-ITEM-SANDBOX-1 holds the facts
about GitHub that are not verified.
