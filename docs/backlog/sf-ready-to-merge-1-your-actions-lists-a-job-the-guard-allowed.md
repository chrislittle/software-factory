# SF-READY-TO-MERGE-1: Your actions lists a job the guard allowed, with the merge command

**DONE 2026-12-31.** PR: feat/sf-ready-to-merge-1-the-job-says-ready-to-merge. Filed 2026-11-29 by SF-COORDINATOR-GUARD-1. Kind: code and schema.

> **Open board** | Closed since this list was last checked | 1 | **SF-READY-TO-MERGE-1** | 2026-12-31. **A job that the guard allowed has the label ready-to-merge, and the app lists it in Your actions with the merge command to copy** |

## What it is

Design section 5, How the coordinator asks the guard. With `mergeCall`
`owner-command` or `not-decided`, a job the guard allows waits at CI with no
`factory:needs-owner` label. The guard refuses any job with that label, so
the label would make the merge command refuse. The status comment's reason
names the commit the guard allowed and the exact merge command.

The app's Your actions lists only jobs with `factory:needs-owner`
(`actionsOf` in `src/app/index.html`). So a job that is ready to merge is not
in Your actions. The owner sees it only when he opens the job and reads the
reason. The session decided on 2026-11-29 that the owner must see "ready to
merge" without reading status comments.

What to build:

- A structured field in the status comment for the owner action, for
  example the commit the guard allowed, the pull request and the command.
  That is a job-status schema change: bump `schemaVersion`, add an entry in
  `docs/schema-changes.md`, change the sample, and keep the app reader and
  the merge command's status writer (`New-SfMergeCommandStatus`) able to read
  and write it. Look at the version in the other open branches first.
- The step table writes the field at CI on an allow with `owner-command`,
  and clears it on every other step. A head that moves makes it old: the
  field names the commit, and the app shows it only for the head commit of
  the job.
- The app lists such a job in Your actions, with the command, and never
  reads the reason text to decide.

## What it must prove

- A node test: a job at CI whose status comment holds the field for its head
  commit is in Your actions with the command; with the field for an older
  commit, or no field, it is not.
- A Pester test: the step table writes the field on an allow with
  `owner-command`, and no other step writes it.
- A schema test and a sample for the new job-status version, and the old
  version still read.
- A mutation for each rule.

## Note of 2026-12-30: the job ticket itself must show it

In the first real job, the owner looked at the list of issues on GitHub and
could not see that job ticket 11 was ready. It had the label `factory:ci`. Only
the status comment said that the guard allowed the merge and which command to
run. The owner asked for a visible sign.

This item also gives the job ticket a label that says that the job waits for the
owner's merge, for example `ready-to-merge`. The name must not start with
`factory:`. The reader of a job takes each such label, except
`factory:needs-owner`, as the state of the job (`Get-SfJobLabelState`), and two
states read as Not known:

- The coordinator adds it when the guard allows the merge and the owner makes
  the merge call. It removes it on a new commit, on a refusal and after the
  merge.
- The label is a sign for people. No merge reads it: the merge command runs the
  guard again on the exact commit (hard rule 12). A test and a mutation check
  prove that a hand-set label merges nothing.
- With `factoryMergesByItself` true, the factory adds no such label.
- While a `start:` label is on the job ticket, each added label can start an
  extra cloud session (SF-CLOUD-WORKER-NOISE-1). So this label goes on only after
  the start labels are off.

## Done (2026-12-31)

What changed:

- **The status comment.** `job-status` is version 6, with the field
  `ownerMerge` (`docs/schema-changes.md`). The step table writes it at CI on an
  allow, when the owner makes the merge call. Every other write writes null.
  Versions 1 to 5 still read.
- **The label.** The coordinator adds `ready-to-merge` as the last label, only
  when no start label is on the job ticket. It removes it on a new commit, a
  refusal, a wait for the owner and a move (`ReadyLabel.ps1`). The merge
  command removes it before it adds `factory:merged`. A failed write of this
  label stops nothing: the line of the run says so. The bootstrap makes the
  label with the others.
- **The app.** Your actions and the job panel show "Ready to merge" with the
  command, for the head commit of the open pull request only. The app checks
  the whole command against the repository, the job and the pull request. If
  one differs, it shows Not known and no command. If the browser refuses the
  clipboard, the panel shows the command in a selected field.
- The demo has one job that is ready to merge.
- No refusal of the guard changed. No merge reads the label or the field.

Found on the way: after the run removed an old start label, its read still held
that label, so `ready-to-merge` came one run late. The read now drops the
labels that the run removed.

Tests: a new Describe in `Coordinator.Tests.ps1` with the real job reader (also
stops at each write, for the add and for the removal), the pure rules of the
label, tests in `StepTable`, `JobStatusComment`, `MergeCommand`, `Bootstrap` and
`JsonListRead`, and the new node file `tests/js/app-ready.test.js`.

Mutation checks: 61 applied, 61 caught.

Not measured yet, for the sandbox: the label on a real job ticket, that it
starts no cloud session, that GitHub takes the label on a target that has no
such label yet, and the copy in the page of `Start-SfApp`.

### The fix round of the review

1. **A job ticket that closed outside the merge command kept the label.** The
   coordinator did nothing for a closed issue. Its run now removes
   `ready-to-merge` and the start labels from a closed job ticket, and nothing
   else (`ClosedJob.ps1`; design section 7, The event of a closed job ticket).
   This also closes SF-CLOSED-START-LABEL-1. The old test "an event on a closed
   issue does nothing" has the new rule. No workflow permission and no guard
   rule changed.
2. **The app did not name the folder for the command.** The panel, the message
   after the copy and the user guide name it now.
3. **Notes.** Comments are beside their code again, two comments and three test
   titles name version 6, and the ready job of the demo has its own item ID.
4. **The Live view, its filter and the counts left out a ready job.** One
   function, `waitsForYou`, now answers for all of them.

5. **The second look: two errors in a row still put `factory:needs-owner` on a
   closed job ticket.** The stop now reads the job ticket before that label. If
   that read fails too, the label goes on (design section 5, One job that
   throws). The stop also looks again after a label repair. Each other write of
   that label comes after a read that shows no closed job ticket.
6. **The status record said "waits for the owner: no" for a ready job.** It now
   names the label that it reports.

Mutation checks of this round: 34 applied, 34 caught. Three survived the first
run, and three new tests catch them.

Not measured yet, for the sandbox: that a merge by hand takes the label off, on
both hosts of the coordinator.
