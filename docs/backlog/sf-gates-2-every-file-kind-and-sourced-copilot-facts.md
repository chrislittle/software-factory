# SF-GATES-2: the gates read every file kind, and the Copilot facts in the instructions tool have a source

**DONE 2026-12-24.** PR: fix/sf-gates-2-every-file-kind-is-read. Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-GATES-2** | 2026-12-24. **The gates read each file kind, and one rule says which git command reaches a remote.** |

## What it is

The independent review of SF-SCAFFOLD-1 left these notes:

- `tools/Update-SfCopilotInstructions.ps1` states three Copilot behaviours
  with no source or date (hard rule 14): Copilot reads `.claude/skills`,
  Copilot code review reads a skill folder named `code-review`, and Copilot
  follows no link.
- The Boundary gate reads no `.cjs` file, and no `<script src>` or
  `<link href>` that loads from another host in an HTML page.
- The SourceHygiene gate skips files with no extension and `.txt` files.
- Git verbs that reach a remote are missing from both git checks:
  `git remote update`, `git submodule update --remote`, `fetch-pack`,
  `send-pack`, `archive --remote` (the re-review ran the first three).
- The guard list has `gh.exe` and `az.cmd` but not `git.exe`. The Boundary
  gate does not read `[Diagnostics.Process]::Start('gh', ...)` or
  `pwsh -c 'gh ...'`.
- The Boundary gate takes the first bare string after `Start-Process` as its
  target, so `Start-Process -ArgumentList push -FilePath git` is missed, and
  it reports every `Start-Process git`, local git included.
- `git -C:dir push` passes the guard (PowerShell splits `-C:` from `dir`);
  whether real git accepts `-C:` is not verified.

## What it must prove

- Each Copilot fact cites the GitHub documentation page and the date read, or
  is measured in `factory-sandbox`, or says it is not verified.
- A planted `.cjs` call and a planted external `<script src>` each fail the
  Boundary gate (tests, with a mutation each).
- Each missing git verb, `git.exe`, `Process.Start` and `pwsh -c` is found
  or blocked (tests, with a mutation each), and `Start-Process` reads its
  `-FilePath` parameter by name.
- A planted control character in a file with no extension and in a `.txt`
  file each fail SourceHygiene (tests, with a mutation each).

## Done (2026-12-24)

This branch is cut from the branch of SF-BOUNDARY-PROCESS-SCAN-1
(`fix/sf-boundary-process-scan-1-process-starts-are-found`), which was not
merged then. This branch holds its commits up to 2b448c3.

**Each note, checked against the code first:**

| Note | Result |
|---|---|
| Three Copilot facts with no source | Fixed here as "not verified". The network settings of the cloud session refuse docs.github.com, so nobody read a page. SF-COPILOT-FACTS-1 holds the work that is left. |
| `.cjs` in the Boundary gate | Fixed here. |
| A page that loads from another host | Fixed here for `src` and `href`. SF-BOUNDARY-PAGE-LOADS-1 holds the other ways. |
| SourceHygiene skips `.txt` and files with no extension | Fixed here. `.svg` was fixed before, by SF-README-2. |
| Git verbs missing from both git checks | Fixed here. |
| `git.exe` in the guard list | Fixed here. |
| `[Diagnostics.Process]::Start` | Fixed before, by SF-BOUNDARY-PROCESS-SCAN-1. |
| `pwsh -c` | Fixed here. |
| `Start-Process -ArgumentList push -FilePath git` | Fixed in the branch of SF-BOUNDARY-PROCESS-SCAN-1, with the function `Get-SfStartedProgram` that this item wrote. |
| Every `Start-Process git` counts, local git too | Decided: it stays. |
| `git -C:dir push` | Measured: it reaches no remote. No rule is needed. |

**What changed:**

- **One rule for git.** `Get-SfGitRemoteCall` in `tests/unit/_ExternalGuard.ps1`
  says which git command reaches a remote. The Boundary gate and the
  external-call guard had two lists, and both missed the same commands. New:
  `remote update`, `remote prune`, `remote show <name>`, `remote add -f`,
  `remote set-head -a`, `submodule update`, `submodule add`,
  `archive --remote`, `fetch-pack`, `send-pack`, `http-fetch`, `http-push`,
  the `remote-*` helpers, `request-pull`, `send-email` and `imap-send`.
  Local git still runs: `remote -v`, `submodule status`, `archive`.
- **The guard reads a list of words.** `git $words` ran a real `ls-remote`
  before, because the guard skipped a word that was not text. This gap was not
  in the notes.
- **`pwsh` and `powershell` count, whatever they run.** They are in the list of
  programs that start another program.
- **A page (`.html`) counts when a `src` or an `href` names another host.** A
  link that a person follows (`a`, `area`) does not count.
- **SourceHygiene has no list of extensions now.** It reads each file that git
  tracks, and each new file that git does not ignore, as before. It skips a
  file only when `.gitattributes` says `binary`. A test fails if that skips
  more than pictures. The wider scan found no control character in the
  repository.
- **The Copilot instructions no longer say that links are not followed.** The
  generated file changed in that one sentence.

**`Start-Process git` stays a finding.** Its verb is inside `-ArgumentList`,
as one text or as a list. A rule for local git there needs a second reader of
git's words. A step that runs local git calls `git`, and the scan reads that.

**`git -C:dir`, measured 2026-12-24 with git 2.43.0 on Linux and no network.**
`git -C:<folder> rev-parse` stops with "unknown option: -C:<folder>" and exit
code 129. Through the guard, PowerShell drops `-C:` when the function passes
its arguments on, so git reads the folder as its command and stops. A test
measures both on the machine that runs it.

**Tests.** 86 new tests: 66 in Boundary, 10 in ExternalGuard and 10 in
SourceHygiene. In the first version, before the code, 64 cases of Boundary and
10 of ExternalGuard failed. The SourceHygiene cases call functions that
the test file holds, so a mutation with the old list of extensions shows that
they fail without the change.

**Mutation checks.** 75 applied, 75 caught, on the merged branch:

- 34 on the rule for git: each new command removed, each option and second
  word, the place of an unknown word, and the local forms;
- 3 on the guard: a list of words, and `git.exe` in the list and in the body;
- 28 on the Boundary gate: `pwsh`, `powershell`, `Start-Process git`, `.cjs`,
  the reader of git's words, and each part of the page rule;
- 10 on SourceHygiene: the old list of extensions, a list with no unknown
  kind, the picture rule, the file names, each kind of git listing, the NUL,
  hidden files, and a text file that `.gitattributes` calls binary.

In the first run 5 of 80 survived. One showed a gap: `git remote show $name`
was read as local. Two got a new planted case, one line had no effect and is
gone, and one was in code that the merge replaced.

**New items:** SF-COPILOT-FACTS-1, SF-BOUNDARY-PAGE-LOADS-1 and SF-GATES-3 (three
more gates skip a file whose name has a letter outside ASCII).
SF-BOUNDARY-INDIRECT-CALLS-1 now names the git forms that the scan cannot read.
