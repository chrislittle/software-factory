# SF-BOOTSTRAP-FOLDER-CASE-1: the bootstrap's advice names one file when a whole folder has the wrong capital letters

**OPEN.** Filed 2026-12-26 by SF-CI-FAST-1, from the review of SF-CI-CALLED-FILES-1. Kind: code.

> **Open board** | Open work | 30 | **SF-BOOTSTRAP-FOLDER-CASE-1** | **When a folder of the target has the wrong capital letters, the bootstrap tells the owner to change the name of only one file** |

## What is wrong

A target can have the folder `Docs/Backlog/` in place of `docs/backlog/`. The
factory then reads none of its files. `New-SfBootstrapPlan` finds this, but it
gives only the first file to `Find-SfTargetPath`. For a folder with `a.md` and
`b.md`, that function says (run on main at 440d0143):

> The target has no docs/backlog/a.md. It has Docs/Backlog/a.md, and the
> factory reads only the exact name. Change the name of that file to
> docs/backlog/a.md.

The owner changes one file. The other files stay in the wrong folder, and the
next plan sees a correct `docs/backlog/` folder, so it says nothing more (read
in the code, not run).

`Get-SfModuleCopyPlan` has the same shape for `.factory/module/`: it names
`factory-commit.txt`, or the first file (read in the code, not run).

## What it must prove

- When only the folder part of the path differs, the sentence names the folder
  that the target has and the correct folder, and tells the owner to change the
  name of the folder. One test each for `docs/backlog/` and `.factory/module/`,
  with two files in the folder.
- When only the name of the file differs, the sentence of today stays (test).
- When the target has both folders, the plan names each file in the wrong one,
  or the wrong folder (test).
- A mutation check for each of the three.
