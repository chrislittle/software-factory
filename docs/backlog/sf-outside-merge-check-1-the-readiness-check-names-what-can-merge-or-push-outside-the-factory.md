# SF-OUTSIDE-MERGE-CHECK-1: the readiness check names a setting that lets a change merge, or a worker push, outside the factory

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: code.

> **Open board** | Open work | 114 | **SF-OUTSIDE-MERGE-CHECK-1** | **A target can have GitHub auto-merge, a Claude Approvals policy that lets Claude approve, or PR Steward, and nothing tells the owner that a change can then merge or change outside the guard** |

## What it is

The guard decides every merge that the factory makes (CLAUDE.md hard rule
12). It cannot stop a merge that something else makes. Design section 3a
(Claude Approvals and the guard) gives the rule for a target that the
factory works, decided 2026-12-04:

- every rule of a Claude Approvals policy file says `claude: comments`;
- GitHub auto-merge and the merge queue stay off for the default branch;
- PR Steward stays off.

The sources, read 2026-12-04:

- With a policy that asks for no person, and GitHub auto-merge or a merge
  queue, "a change can merge without anyone acting". Claude's approving
  review "can meet a GitHub branch rule that requires one approval"
  (https://code.claude.com/docs/en/approvals-github-rules).
- PR Steward pushes commits to a pull request by itself. A merge by PR
  Steward is "left to GitHub's branch rules"
  (https://code.claude.com/docs/en/pr-steward-security).
- A pull request that PR Steward watches has the label
  `claude-pr-steward-watching` (https://code.claude.com/docs/en/pr-steward).

Nothing checks these rules today. `Test-SfFactoryReady` reads the branch
rules of the default branch (design section 13). It does not read a policy
file, the auto-merge setting or the PR Steward label.

How the factory already does it: the readiness check, and the reads in the
boundary folder that it uses. This item adds lines to that check. It adds
no new mechanism.

When the check is built, change the merge queue row of `docs/plans.md`: it
says that nothing checks the merge queue, and `PlanTable.Tests.ps1` holds it.

## What it must prove

- Before the code: which GitHub read gives each fact, from GitHub's
  documentation with the date, or from a sandbox measurement. Whether
  GitHub gives the repository's auto-merge setting and the merge queue rule
  to the factory's token is not verified.
- `Test-SfFactoryReady` has one line for each fact: Passed, a problem that
  names the setting, or Not known when the read failed. A failed read is
  never Passed.
  - "Auto-merge": the repository lets a pull request merge by itself.
  - "Merge queue": a rule of the default branch uses a merge queue.
  - "Claude Approvals policy": a file `.claude/approvals.yml` or
    `.claude/approvals.yaml` on the default branch, in any folder, has a
    rule or an override with `claude: approves`.
  - "PR Steward": an open pull request of a job has the label
    `claude-pr-steward-watching`.
- The policy file is text that anybody with write access can change. The
  reader parses it as data only, and a file that does not parse is Not
  known.
- Each line has a test with data that can disagree, and a mutation check.
  Each read lives in the boundary folder, and the tests mock it.
- The words of each line follow the owner-words skill, and the bootstrap
  shows the same lines in Your actions (design section 13).
- Design section 13 names the new lines.
- Out of scope, with a reason in the Done section: what the coordinator
  does when a commit that it did not start appears on a job branch. Find
  how the guard treats a moved head first (design section 5, Merging).
