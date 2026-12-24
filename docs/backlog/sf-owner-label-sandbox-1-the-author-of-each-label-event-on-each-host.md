# SF-OWNER-LABEL-SANDBOX-1: no sandbox run shows the author of each label event on each host

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1. Kind: sandbox proof.

> **Open board** | Stage 2: flows | 54 | **SF-OWNER-LABEL-SANDBOX-1** | **The rule for who may clear the owner wait is proven by tests only, and the author that GitHub writes on the coordinator's label events is not measured** |

## What it is

SF-OWNER-LABEL-RULE-1 reads the author of each label event of a job ticket
(design section 4, The labels of a job ticket that gate a step). Unit tests
prove the rules on events in the shape that GitHub gave for the owner's own
label writes. These facts are not measured:

- the login and `performed_via_github_app` of a label event that a workflow
  made with `GITHUB_TOKEN`, and of one that a cloud scheduled task made. The
  reader takes the login `github-actions[bot]` with the App or with no App;
- whether GitHub makes a `labeled` event for each label that a new issue has
  at its start (intake, or the owner's new issue page);
- how late GitHub lists a label event after the write;
- what the events show after a person renames or deletes a label of the
  repository. A deleted label can leave a job ticket with no event.

If the App field or the login is another value, the coordinator's own round
or work type does not count, and each job waits for the owner.

## What it must prove

Runs in `factory-sandbox` with the owner's approval, with the values recorded
in the item and in a fixture under `tests/fixtures/`:

- The label events of one job that each host moved: the login, the App and
  the time of each.
- A job whose wait another account removed: the next coordinator run sets the
  label again, and no worker starts. The owner removes the label, and the job
  goes on.
- A second round and a routed work type that the coordinator wrote do not
  make the job wait.
- The events of a new issue with a label, and of a label that was renamed and
  one that was deleted.
