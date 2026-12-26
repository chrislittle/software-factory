# SF-BOOTSTRAP-PATH-CASE-1: the bootstrap reads two target files whose paths differ only in case as one

**DONE 2026-12-25.** PR: fix/sf-ci-called-files-1-called-files-are-read. Filed 2026-12-24 by the review of SF-BOOTSTRAP-VOUCH-2. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOOTSTRAP-PATH-CASE-1** | 2026-12-25. **Two files of the target whose paths differ only in case count as two files** |

## What is wrong

Git holds `.factory/settings.json` and `.factory/Settings.json` as two files.
A table made with `@{}` ignores case, so the second text replaces the first.
SF-BOOTSTRAP-VOUCH-2 fixed this for the open pull request. These places keep
the shape (traced, not measured on a real target):

- `Read-SfBootstrapTarget`: the tables `files` and `blobs`. Its list of files
  to read also uses `-in` and `-match`, which ignore case. The plan can then
  read the text of `.factory/Settings.json` as the settings file.
- `New-SfBootstrapPlan`: `$paths -contains` and `-notcontains`. A target that
  has only `.factory/Settings.json` counts as one that has the settings file,
  but the coordinator reads the other path.
- `Get-SfBacklogImport`: the table `imported`. An entry can count as imported
  because of another file.
- `Get-SfModuleCopyPlan`: the table `named`.

## What it must prove

- With two such files in the target, each place above uses the text and the
  blob id of the exact path (one test for each place).
- A target that has only the path in another case gets the factory's file
  planned, or a stop that names both paths (test).
- A mutation check: with a table that ignores case, the tests fail.

## Done (2026-12-25)

SF-CI-CALLED-FILES-1 built it, and SF-CI-FAST-1 checked it and closed this item
on 2026-12-26, on main at 440d0143. The tables of the target's files, of the
blob ids, of the imported entries and of the module copy see case. A target that
has a file of the factory only in another case gets a stop or a line that names
both paths.

Mutations in a copy: 6 applied, 6 caught. Each of the five tables ignores case
again (the module copy has two), and a file in another case counts as the
exact file.

The advice for a whole folder in another case names only one file:
SF-BOOTSTRAP-FOLDER-CASE-1.
