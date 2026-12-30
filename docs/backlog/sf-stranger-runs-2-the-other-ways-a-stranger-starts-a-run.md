# SF-STRANGER-RUNS-2: a stranger can still start a run in other ways than a comment, a new issue or a fork's pull request

**OPEN.** Filed 2026-12-24 by SF-STRANGER-RUNS-1. Kind: design and code.

> **Open board** | Open work | 144 | **SF-STRANGER-RUNS-2** | **A finished CI run of a fork, a closed issue, a label from an issue template and each comment on a cloud scheduled task can still start a run for a stranger** |

## What is wrong

SF-STRANGER-RUNS-1 closed three ways on the GitHub Actions host: a comment,
an opened issue and a fork's pull request event (design section 14.5, Who can
start a run). These ways stay open on a public target while the owner has set
no limit on comments, or after the limit ended:

1. **A finished CI run of a fork's pull request** (`workflow_run`). The
   coordinator run gets no issue number, so it does intake and steps every
   open job ticket. A field for a condition is there:
   `workflow_run.head_repository` (npm `@octokit/webhooks-types` 7.6.1, read
   2026-12-24). SF-STRANGER-RUNS-1 did not use it: this event moves a job out
   of CI, the host has no hourly backstop, and no sandbox run shows the
   payload yet (SF-ACTIONS-HOST-EVENTS-1).
2. **The close of an own issue** (`issues`, `closed`). A stranger can close an
   issue that they opened. The run then does nothing. The condition cannot
   drop the event safely: the owner can make that issue a job ticket.
3. **An issue that a bot opens.** The condition lets it through. The run then
   does nothing unless the issue is a job ticket. That a GitHub App that is
   not installed on the target cannot open an issue is not verified.
4. **A target with a cloud scheduled task.** Each issue event and each comment
   starts a run of the coordinator from the owner's Claude plan
   (`src/routines/README.md`). GitHub events over the hourly cap are dropped
   (design section 5). Whether the trigger can filter on the author of a
   comment is not verified. The limit on comments is the only stop today.
   Since SF-PAUSE-WAKE-1, a comment on the control issue does intake and steps
   every open job there when the pause is off.
   The cloud worker tasks start only on a label. A stranger cannot set a
   label by hand, but see way 5.
5. **An issue template of the target that sets a label.** A stranger opens an
   issue from the template. The condition skips the job for `opened`. If
   GitHub also sends `labeled` for the template's label, that event starts
   the job: the condition does not judge its sender. That GitHub sends
   `labeled` in this case is not verified. A template that sets a label of
   the factory is worse: a stranger's issue then has a label that a trusted
   account sets by hand today.
6. **An account that the owner took out of the settings file.** The list in
   the workflow is a copy from the install. An account that is no longer in
   `owners` or `trustedSources` stays in that list, and the readiness check
   does not report it. A comment or a new issue of that account still starts a
   run. The run steps a job from the settings file of that moment, and the
   comment is no proof. Found by the security pass of SF-STRANGER-RUNS-1
   (2026-12-24, Low).

## The owner's question of 2026-12-30

The owner asked if a person on a public repository can open an issue with a
label that starts the factory. The owner expects public projects that accept
contributions.

- GitHub's pages, read 2026-12-30: a person needs the triage role to apply a
  label
  (https://docs.github.com/en/issues/using-labels-and-milestones-to-track-work/managing-labels).
  GitHub drops the labels of a new issue made through the REST interface by a
  person with no push access
  (https://docs.github.com/en/rest/issues/issues).
- A template can add its labels to each issue made from it
  (https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms).
  The page names no permission for this. So way 5 is the case to close.
- A proposal for way 5: the readiness check reads the issue templates of the
  target. It says Missing when one of them sets a label that starts with
  `factory:` or `start:`.
- A helper with the triage role can apply each label. The design must say
  what such a person can start, for a project with helpers.

## What it must prove

- For way 1: a sandbox payload of a finished CI run from a branch of the
  target and from a fork. Then a condition, with a test that runs it for both
  and a mutation check of each.
- For ways 2 and 3: a decision, written in design section 14.5, to accept
  them or to stop them.
- For way 5: a sandbox issue from a template with a label, opened by an
  account with no access, with the events that GitHub sent. If `labeled` is
  one of them, a condition on that event, with a test and a mutation check.
  Also a check of what a factory label from a template does.
- For way 6: a readiness line, or a sentence in it, that names each account of
  the workflow's list that the settings file does not have, with a test and a
  mutation check. Or a decision in design section 14.5 to accept it.
- For way 4: Claude's page of the trigger filters, read with the date. Then
  the filter in `src/routines/README.md`, or the words that say it cannot be
  done.
