# SF-OWNER-LABEL-SANDBOX-1: no sandbox run shows the author of each label event on each host

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1. Kind: sandbox proof.

> **Open board** | Stage 2: flows | 54 | **SF-OWNER-LABEL-SANDBOX-1** | **No run shows that the owner can clear a wait, or that a cloud worker cannot: the author that GitHub writes on those label events is not measured** |

## What it is

SF-OWNER-LABEL-RULE-1 reads the author of each label event of a job ticket
(design section 4, The labels of a job ticket that gate a step). Unit tests
prove the rules on events in the shape that GitHub gave for the owner's own
`labeled` events. These facts are not measured:

- **the shape of an `unlabeled` event.** Each answer of the owner to a wait is
  one. If it has no field `performed_via_github_app`, each removal by the
  owner is Not known, and a job that waited one time stays stuck. The pause
  and the release stop read the same event (SF-MERGE-PROOF-SANDBOX-1);
- **the App of a label event that a cloud scheduled task, or a worker in
  Anthropic's cloud, made.** Its comments carry the owner's login and the App
  `claude`. If its label events carry null for the App, they look the same as
  the owner's own, and such a worker can clear the owner wait, lower the
  round and replace the work type;
- the login and `performed_via_github_app` of a label event that a workflow
  made with `GITHUB_TOKEN`. The reader takes the login
  `github-actions[bot]` with the App or with no App;
- whether GitHub makes a `labeled` event for each label that a new issue has
  at its start (intake, or the owner's new issue page);
- how late GitHub lists a label event after the write;
- what the events show after a person renames or deletes a label of the
  repository. A deleted label can leave a job ticket with no event.

If the App field or the login of the coordinator is another value, the
coordinator's own round or work type does not count, and each job waits for
the owner.

## What it must prove

Runs in `factory-sandbox` with the owner's approval, with the values recorded
in the item and in a fixture under `tests/fixtures/`:

- An `unlabeled` event that the owner made on the GitHub page, recorded
  whole: it has the field `performed_via_github_app`, and its value is null.
  If the field is not there, the rule changes first.
- A `labeled` and an `unlabeled` event that a cloud scheduled task made, and
  the same two from a worker in Anthropic's cloud: the login and the App of
  each. If the App is null, the design says how the factory tells such a
  worker from the owner before a cloud worker runs on a real target.
- The label events of one job that each host moved: the login, the App and
  the time of each.
- A job whose wait another account removed: the next coordinator run sets the
  label again, and no worker starts. The owner removes the label, and the job
  goes on.
- A second round and a routed work type that the coordinator wrote do not
  make the job wait.
- The events of a new issue with a label, and of a label that was renamed and
  one that was deleted.
