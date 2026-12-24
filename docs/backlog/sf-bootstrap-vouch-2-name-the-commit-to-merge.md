# SF-BOOTSTRAP-VOUCH-2: the bootstrap names the commit it checked when it asks the owner to merge, and filters every name it prints

**DONE 2026-12-24.** PR: fix/sf-bootstrap-vouch-2-name-the-checked-commit.
Filed 2026-11-29 by SF-BOOTSTRAP-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOOTSTRAP-VOUCH-2** | 2026-12-24. **The bootstrap names the full commit id to merge, and prints every name from GitHub as plain text.** |

## What is wrong

The security pass of SF-BOOTSTRAP-1 (notes, Low):

- The bootstrap vouches for its pull request as it is when it reads it. A push
  made later is not checked, and the line "Merge the bootstrap pull request
  #N" does not give the commit id, so the owner cannot see that the head he
  merges is the one checked.
- File paths read from a pull request or the target, and the import sources,
  reach the terminal without the control-character filter that issue titles
  now get.

## What it must prove

- The merge line names the commit id the bootstrap checked, and says to merge
  only when GitHub shows that commit as the head (test).
- Every name the bootstrap prints from GitHub goes through the same filter
  (test with a control character in a path and in an import source).

## Done (2026-12-24)

The branch is stacked on
`fix/sf-bootstrap-base-race-1-build-on-the-commit-that-was-read`.

**The commit.**

- The merge line names the full commit id and says to merge only when GitHub
  shows that commit as the head. It gives a command that shows the head. For
  the pull request of an earlier run, it is the commit that the bootstrap
  checked. For the pull request that this run opened, it is the commit that
  `New-SfBootstrapPullRequest` made and returned.
- With `-PlanOnly`, and in the text of the pull request, no commit is made
  yet. The line names none, and says that the report of the run that opens
  the pull request names it.
- All evidence belongs to the named commit. Before, the commit list and the
  file list were read by the number of the pull request, and the texts by the
  head id. A push between them could give a mix. Now the commit list counts
  only when its one commit is the head that GitHub gave. The parent comes from
  that entry. The changed files are the difference between the file trees of
  that commit and of its parent (`Read-SfBootstrapCommitChange`), and each
  text is read at that commit. The file list of the pull request is not read.
- When the list gives another commit, or an id is not full, the commit is Not
  known. The bootstrap then vouches for nothing, and says to run it again.
- When GitHub gives no full id for the commit that a run made, the run makes
  no branch.

**Changes that came with it.** A pull request with more than one commit, or
with a parent outside the default branch, gives that one reason: its files are
not read, because it is refused already. Two paths that differ only in case
are two files; before, the second could hide the first. A file that is not a
plain file (a symbolic link, a program file, a submodule) does not match a
planned file. The texts are compared character by character: `-cne` skips
characters that do not show, so a changed text passed (measured 2026-12-24;
a mutation check found it).

**The filter.** `ConvertTo-SfPlainText` is the filter that issue titles had,
as one function: a line break or a tab becomes a space, and other control and
format characters go out. Before, it removed a line break and joined the two
words. It changes only text that a person reads. The data for the comparison,
the import sources in the plan and the planned file paths stay as they are.
Every place that was checked:

| Text | Where the filter is |
|---|---|
| Stop reasons: paths, the author, logins, error texts, a refused registry or settings file | the report |
| Labels, planned files, the address of the pull request, the CI sentence, import sources and titles, notes | the report |
| The failed step, and what GitHub said | the report |
| Your actions: paths, work type names, logins, the default branch, the reason and the bypass names of branch protection, copy and script sentences | each line in the plan, then the report |
| The text of the pull request: file lines and Your actions | the plan |
| `tools/Install-SfFactory.ps1` | it prints only the report |
| `Test-SfFactoryReady` | none: SF-READY-PLAIN-TEXT-1 |

An action with several lines is now a list of lines in the plan, so a line
break inside a name does not add a line. The other fields of the object that
`Invoke-SfBootstrap` returns hold the texts as they were read.

**Documents.** Design section 13 (steps 5 and 6), the README and
`docs/agent-guide.md` name the commit.

**Tests.** `tests/unit/Bootstrap.Tests.ps1` (156) and
`tests/unit/BootstrapRun.Tests.ps1` (104): the merge line of both cases and of
a plan; a push between the two reads; the difference of two file trees; the
refusals; the filter with a control character and a line break in a path, an
import source, an author, a label, a branch name and an error. 36 of the
first tests failed on the old code. The tests of the review round were
written together with its code; the mutations show that each can fail. The mocks in `ActionsBootstrap.Tests.ps1`,
`InstallNovice.Tests.ps1` and `WorkTypeScriptBootstrap.Tests.ps1` answer the
new reads.

**Mutation checks: 57 applied, 57 caught** (43 before the review, 14 for its
fixes; 5 of the 43 ran again after the fixes). The first run had 5
survivors. Four were missing tests, now added. One condition was not needed,
and it is removed. The mutations:

- the tree read (14): a file list that is cut short, or that is missing, is
  used; the head, or the parent, is not checked; paths ignore case; folders
  count; a removed file is not named so; the id, or the mode, is not
  compared; a file that is not plain gets a text; changed is named added; an
  empty list becomes "not read"; the text is read at the parent; a file with
  no text stops the run;
- the commit (12): the missing id of a made commit reported as a refused
  write; a head id that is not full; a listed commit that is not
  the head; more than one commit; the made id not checked; another id
  returned; the head named with no check; the vouching with no id; a short id
  in the line; no id given to the line; the line not replaced; the base
  commit named;
- the vouching (4): `-cne` for the text; paths that ignore case (3);
- the words and the filter (13): "made" and "checked"; line breaks; format
  characters; control characters; no filter in an action, a file line, the
  pull request text, Your actions, the default branch, a title and the report;
  the PC task and the backstop lines not split;
- the review round (14): `.Keys` in each of the five places; the base branch
  not read, or a missing one read as `main`; a missing base, an unknown
  default branch, or another base accepted; the base compared without case;
  the default branch not given; format characters above U+FFFF kept; emoji
  removed.

**The review: FIX FIRST.** What it found, and what was done:

1. Must fix. The trees and the plan are tables keyed by paths, and the code
   read `.Keys`. With a root file named `Keys`, PowerShell gives that entry.
   The bootstrap then refused its own unchanged pull request, with false
   reasons. Fixed with `get_Keys()` in all five places. The two trees and the
   compared tables keep the case of a path, and tests hold that.
2. The filter left format characters above U+FFFF. Fixed. An emoji and an
   accented letter stay. An emoji that is joined from several with a
   zero-width joiner still comes apart, because the joiner is a format
   character.
3. The branch that the open pull request merges into was not checked. Fixed:
   the bootstrap vouches only when it is the default branch. A missing one,
   or an unknown default branch, is Not known.
4. `Invoke-SfBootstrap` returns `Error` and `PullRequestUrl` raw. They stay
   raw for code, and the function's help now says that only `Report` is safe
   to print.
5. The powershell-traps skill now has the trap of finding 1.

The same shape, `.Keys` or `.Count` on a table keyed by paths, is also in
`Get-SfModuleCopyPlan` and `Read-SfFactoryModuleSource`. It is not a defect
there: each key has a folder in front (`.factory/module/`,
`src/SoftwareFactory/` or `schemas/`), so it is never `Keys`. Tables that
ignore case are a real gap in other places: SF-BOOTSTRAP-PATH-CASE-1.

**Not verified.** No sandbox run was made, and GitHub's documentation could
not be read from this session. SF-BOOTSTRAP-PIN-SANDBOX-1 now also proves the
reads of the open pull request. The command in the merge line uses the field
`headRefOid`, which `gh pr view --help` lists (gh 2.89.0).

**New items.** SF-BOOTSTRAP-PATH-CASE-1: other places read two files whose
paths differ only in case as one. SF-READY-PLAIN-TEXT-1: the readiness check prints names from
GitHub with no filter. SF-ORDINAL-COMPARE-1: other compares of a text skip
characters that do not show.

**The re-check** of the review round said SHIP, with one Low note: half of a
character pair (a lone surrogate) stays in a printed line. It only prints a
character that does not show, and a Git path in UTF-8 cannot hold one. It is
not changed. **The security pass** said CLEAN, with one Low note, filed as
SF-BOOTSTRAP-MERGE-COMMAND-1. The full suite on that commit (33ca8b4) passed.
