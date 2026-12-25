# SF-NO-ITEM-SANDBOX-1: a job ticket with no item ID gets one comment in a sandbox run

**OPEN.** Filed 2026-12-24 by SF-STATUS-NO-ITEM-1. Kind: probe.

> **Open board** | Open work | 146 | **SF-NO-ITEM-SANDBOX-1** | **No sandbox run shows that a job ticket with no item ID gets one comment, and not two** |

## What is wrong

SF-STATUS-NO-ITEM-1 proved its comment with a model of GitHub in
`tests/unit/Coordinator.Tests.ps1`. A builder writes to no repository, so no
sandbox run was made. Three facts are not verified:

- that the comment list of an issue can lack a new comment for a short time;
- that the field `comments` of the issue counts that comment at that time, and
  that `updated_at` of the issue changes with it. If neither the list nor the
  count shows the comment, a later run can write a second one;
- that the issue events hold an event `renamed` with `created_at` for each
  change of the title, and how soon GitHub lists it. GitHub documents the event
  (its page "Issue event types"). A normal risk is accepted only by that event
  (design section 4).

## What it must prove

- In `factory-sandbox`, a job ticket with no item ID in its title gets one
  comment and the label `factory:needs-owner`, after two or more coordinator
  runs. No worker starts.
- A read of the issue and its comments directly after the comment: the item
  records the count, the length of the list and `updated_at`.
- A read of the issue events directly after a change of the title: the item
  records the event `renamed`, its `created_at`, and when it came.
- After the title is corrected and the label is removed, the job goes on, and
  there is one status comment.
