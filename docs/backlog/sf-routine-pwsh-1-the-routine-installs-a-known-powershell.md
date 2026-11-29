# SF-ROUTINE-PWSH-1: the coordinator routine installs PowerShell by a pinned version and a checked file

**DONE 2026-11-29.** PR: fix/sf-routine-pwsh-1. Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code and probe.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTINE-PWSH-1** | 2026-11-29. **The coordinator prompt installs PowerShell 7.5.4 from its exact file, checks its SHA256 hash, and stops on a failure** |

## What it is

The coordinator routine's prompt (`src/routines/coordinator.prompt.md`)
tells the routine to download the newest stable PowerShell release from the
PowerShell GitHub release page when `pwsh` is not on PATH. The cloud
environment's network allows that host (measured by the coordinating
session for SF-COORDINATOR-1); it refuses the PowerShell Gallery
(SF-CLOUD-BUILDER-1).

"The newest" changes by itself, and nothing checks the file. CI pins the
versions it installs (AGENTS.md section 3). The routine should do the same:
one version, and the file's SHA-256 checked against the value the release
publishes, before it runs.

Whether the "Default" cloud environment already has `pwsh` is not measured.

## What it must prove

- A probe in `factory-sandbox`: a routine run says whether `pwsh` is on PATH
  in the "Default" environment.
- The prompt names one version and the check of its SHA-256, and a test of
  the prompt fails when the version or the check is missing.
- The version is changed in one place only.

## Done (2026-11-29)

**Measured first.** The coordinating session read the logs of two runs of
the factory-sandbox coordinator cloud scheduled task (formerly a routine) on
2026-11-29:

- The "Default" cloud environment has no `pwsh` on PATH. `command -v pwsh`
  found nothing in both runs.
- The releases/latest page of the PowerShell repository answered HTTP 403
  through the egress proxy. The GitHub REST interface for that repository
  was refused.
- The direct address of the 7.5.4 Linux x64 file answered HTTP 200
  (75,396,784 bytes). That `pwsh` ran `Invoke-SfCoordinatorRun`.
- Both runs sent a push notification to the owner's phone by themselves.

**The pinned version and its hash.** PowerShell 7.5.4, file
`powershell-7.5.4-linux-x64.tar.gz`, SHA256
`1fd7983fe56ca9e6233f126925edb24bf6b6b33e356b69996d925c4db94e2fef`. Source:
the v7.5.4 release notes and the release's `hashes.sha256` file (UTF-16
text), both read 2026-11-29. The two values agree. A download of the file on
2026-11-29 (75,396,784 bytes) passed `sha256sum -c` with this value.

**What changed.**

- `src/routines/coordinator.prompt.md`, step 3: if `command -v pwsh` finds
  nothing, the cloud scheduled task runs one Bash chain. The chain sets
  `url=` (the exact file address) and `sha256=` once, downloads with
  `curl -fsSL`, checks with `sha256sum -c -`, and only then extracts. The
  commands are joined by `&&`, so a failed download or check stops the
  chain. If a command fails, the cloud scheduled task reports the error and
  stops before step 4. It never downloads from another address or in another
  version. The words "latest" and "newest" are gone.
- A new rule: "Do not send a push notification."
- `src/routines/README.md`: a section on the pinned version (the
  measurements, the hash source with its date, how to change the version),
  and why the prompt forbids a push notification. The README holds no
  version and no hash of its own.
- `docs/design.md` section 5: one sentence on the pinned install.
- The chain ran as written in Git Bash on the PC: it passed with the real
  hash, and a wrong hash stopped it before the extract.

**Tests** (`tests/unit/CoordinatorRoutine.Tests.ps1`, 9 new or stricter):
the prompt names exactly one address, the exact Linux x64 file, with the
same version in the tag and the file name; the version is on one line only;
the hash is written once and the check reads it; one `curl`, the check
comes after the download and before the extract, and both are joined by
`&&`; no "latest" or "newest" and no other download source; the stop rule
and the other-address rule; the push rule is the only text about a
notification; the README names the source and its date and holds no
version or hash. The run before the change: 9 failed, 9 passed. After: 18
passed.

**Mutation checks: 18 applied, 18 caught.** Second download address; an
arm64 file; tag and file versions differ; version written twice; hash
written twice; hash check removed; check moved after the extract; `&&`
broken after the check; `&&` broken after the download; the word latest;
a second downloader (`wget`); stop rule removed; other-address rule removed;
push rule removed; a notification asked for in step 5; README holds the
hash; README holds the version; README source date removed.

**Left out, filed:** SF-ROUTINE-PWSH-PROBE-1. Nothing yet ran the new prompt
in the cloud: whether `sha256sum` and `mktemp` are on PATH there, and
whether the push rule stops the push notification, are not measured. The
coordinating session pastes the new prompt into the cloud scheduled task
after the review.
