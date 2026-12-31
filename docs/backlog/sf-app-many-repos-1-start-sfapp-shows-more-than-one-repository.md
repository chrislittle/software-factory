# SF-APP-MANY-REPOS-1: Start-SfApp shows more than one repository, with a list to switch

**OPEN.** Filed 2026-12-31 by SF-APP-DESIGN-A-1. Kind: code.

> **Open board** | Open work | 165 | **SF-APP-MANY-REPOS-1** | **The app shows one repository: an owner with two targets starts Start-SfApp two times and has two pages** |

## What is wrong

`Start-SfApp -Repository` takes one repository. The top bar shows its name as
text, because there is nothing to choose. An owner with two targets runs the
command two times, in two PowerShell windows, and has two pages. No page shows
that a job of the other target waits for the owner.

The page itself can already switch: a snapshot file with two or more
repositories gives a button in the top bar, with a dialog of their names.

## What to decide first

- How the owner names the repositories: a list in the command, or a file on the
  PC. A target name never goes into this repository.
- What is read, and when. Each read of a target uses GitHub requests of the
  owner's `gh` sign-in. The reads of two targets share one limit.

## What it must prove

- `Start-SfApp` with two repositories serves both, and the button of the top bar
  switches between them. With one repository, the top bar still shows text.
- An owner action goes only to the repository that the page shows. A test changes
  the repository while an action runs, and the action does not reach the other one.
- The server refuses a repository that the command did not name.
- A read of one repository that fails does not change the view of the other one.
- The top bar says when a job of another repository waits for the owner, or it
  says Not known. It never says that nothing waits when nobody read it.
- Each refusal has a mutation check. A read of `factory-sandbox` and of
  `factory-sandbox-public` in one page is looked at.
