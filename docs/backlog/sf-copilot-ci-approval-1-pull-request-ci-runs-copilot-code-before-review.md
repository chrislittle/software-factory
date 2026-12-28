# SF-COPILOT-CI-APPROVAL-1: the bootstrap checks that pull request CI cannot leak a secret or write when Copilot's code runs before review

**OPEN.** Filed 2026-12-02 from an owner question about the Copilot setting "Require approval for workflow runs". Kind: check, before cut-over.

> **Open board** | Open work | 101 | **SF-COPILOT-CI-APPROVAL-1** | **With Copilot's workflow approval off, a target's pull request CI runs unreviewed code, and nothing checks that CI has no secret and no write token** |

## What it is

The Copilot cloud agent (formerly Copilot coding agent) has a repository
setting, "Require approval for workflow runs". GitHub's page says: "By
default, GitHub Actions workflows will not run automatically when Copilot
pushes changes to a pull request"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/configuring-agent-settings,
read 2026-12-02). With the setting on, a person must press "Approve and run
workflows" on the pull request. The factory works with nothing pressed, so a
target that uses the Copilot cloud agent needs the setting off. The owner
switched it off in `factory-sandbox` on 2026-11-29 (docs/owner-actions.md).

The same page warns that with the setting off, unreviewed code written by
Copilot may "gain write access to your repository or access your GitHub
Actions secrets". The guard does not close this risk. The guard refuses a
merge without proof, but CI runs on the pull request before any review.
Copilot's change can also change the workflow file that CI runs
(compare SF-CI-RESULT-STEP-1).

The REST call that approves a waiting run, POST
`repos/<owner>/<repo>/actions/runs/<run_id>/approve`, is documented for "a
pull request from a public fork of a first time contributor"
(https://docs.github.com/en/rest/actions/workflow-runs, read 2026-12-02).
The page does not name Copilot. Whether it approves a Copilot run is not
verified, and the factory does not rely on it.

GitHub's pages do not say who can approve, whether each new push needs a
new approval, or which token permissions an unapproved run gets. Each of
these is not verified.

## The way chosen

Keep the setting off, and make pull request CI harmless:
- every workflow that a `pull_request` event (or any event a Copilot push
  starts) runs asks for a read-only `GITHUB_TOKEN`;
- no such workflow reads a secret;
- work that needs a secret or a write (a deploy, a release) runs only on
  `main` after the merge.

## What it must prove

- The bootstrap reads the target's workflow files and names, by file and
  job, each workflow that a pull request event starts and that asks for a
  write permission or reads a secret. Each is a Your actions line. A file it
  cannot read or parse is Not known, never a pass.
- `Test-SfFactoryReady` has the same line. A Copilot work type that is on,
  with such a workflow present, is Missing.
- Which events a push by the Copilot cloud agent starts, and the token
  permissions such a run gets, measured in `factory-sandbox` with the
  setting off. Record the run, the event and the permissions.
- A Copilot change to a file under `.github/workflows/` waits for the owner
  before its CI runs, or the design says why it does not need to. The
  risky-path floor already sends it to the security pass before a merge,
  but CI runs before that.
- docs/design.md says the rule, with the sources and their dates, in the
  section on the Copilot cloud agent.
- The user guide tells the owner what the setting is and why the factory
  needs it off.

## Measured outside the sandbox (2026-12-16, SF-OUTSIDE-FINDINGS-1)

Another session saw it in a private repository (issue 128 of this
repository): CI on a pull request of the Copilot cloud agent waited for an
approval click, with the run conclusion `action_required`, and used no
runner time. So with the setting on, no CI result comes and no fix round
can start (SF-COPILOT-FIX-ROUND-1).

## Note from SF-ACTIONS-HOST-PR-1 (2026-12-28)

A Claude cloud builder now opens the job's pull request after its push, before
the review (design section 14.5, Who opens the job's pull request). So the CI
of that pull request also runs code that no reviewer has read, and GitHub asks
for no approval (measured once, SF-CLOUD-BUILDER-1). Before this change the
push of a cloud builder already started each workflow that runs on a push. The
check of this item must therefore count for a Claude cloud builder too, not
only for a Copilot work type.
