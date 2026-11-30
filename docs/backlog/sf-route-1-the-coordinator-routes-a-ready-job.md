# SF-ROUTE-1: the coordinator routes a job at Ready that has no work type label

**DONE 2026-11-29.** PR: feat/sf-route-1. Filed 2026-11-29 by the session that runs the sandbox flows. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-1** | 2026-11-29. **The coordinator chooses the work type of a job at Ready that has no work type label, and writes its label.** |

## What is wrong

Measured 2026-11-29 in `factory-sandbox`: the coordinator cloud scheduled task
ran on job 41 at Ready with no `worker:<type>` label. It made the job wait for
the owner with "Not known: the job ticket has no work type label." The session
added the label by hand, and then the line ran.

Routing exists (`Select-SfWorkType`, design section 7, SF-REGISTRY-1), but
nothing calls it. The step table at Ready reads only a work type label that
somebody else set.

This item folds in SF-ROUTE-NOT-BUILT-1: a job that only a not-built work type
can take says "The job waits for the owner", though no owner can accept a
not-built type (design section 14.7).

## What to build

- At Ready with no work type label, the coordinator gives `Select-SfWorkType`
  what the job ticket and its item file say: the size label, a risky path
  (from the item's paths and the settings file's risky paths), and the needs
  the item names.
- A fact the coordinator cannot read is Not known: the job waits for the
  owner, never a guess.
- On a chosen type, the coordinator writes the one `worker:<type>` label, and
  the next step starts the builder as before.
- A work type label that is already on the job (the owner's pin,
  SF-ROUTE-PIN-1) is never replaced.
- No usable type: the job waits with a true sentence. Only not-built types
  can take it: the sentence says the factory cannot build it.

## What it must prove

- Tests first: routing to each kind of builder (the PC builder for a risky
  path, a PC tool, a local suite run and size L; the cloud builders for size S
  or M); the owner's label wins over routing; each Not known input (no size
  label, two size labels, no item file, the item file not on main, no Paths
  line, no Needs line, a wrong word, no settings) makes the job wait for the
  owner; only not-built types gives the sentence of SF-ROUTE-NOT-BUILT-1.
- A kill-resume test at the label write, with the comment lock and with
  `-Lock none`: one end state, one work type label, one builder start.
- A mutation of each new rule fails its test. Every fake that a loop calls
  has a call limit, and every mutation run has a time limit.
- In `factory-sandbox`, by reading only: what a job like job 41 would get.

## Done (2026-11-29)

**Design first.** `docs/design.md` section 4 (the item file's Paths and Needs
lines), section 5 (a new Ready row of the step table, and what the job reader
reads at Ready), section 7 (How the coordinator routes a job) and section 14.7
(a not-built type never makes a job wait for the owner). The target's backlog
README template names the two lines.

**What changed.**

- `Get-SfJobRouting` and `Get-SfJobRouteFacts` (new,
  `Private/registry/JobRouting.ps1`, pure) build the facts for
  `Select-SfWorkType`: the one `size:` label; a risky path from a `risk:`
  label, or from the Paths line through `Test-SfRiskyPath` with main's
  settings; the needs from the Needs line. Each fact that cannot be read is
  Not known, with its own sentence.
- The job reader reads the item file that the job ticket names from the
  default branch (`Read-SfCoordinatorDefaultBranch`, then the merge proof's
  `Get-SfMergeProofFile`: HTTP 404 is found false), only at Ready with no
  work type label. A read GitHub does not answer is a failed read.
- The step table at Ready with no work type label gives the step `route`:
  the `worker:<type>` label, then the status comment, which shows the type.
  The next step starts the builder as before. A waits answer waits (for the
  owner only when it says so); a not-known answer, or a routing document of
  another shape, waits for the owner. A label that is on the job is never
  replaced.
- In one run, a read after the label write that does not list that label is
  Not known, and the run stops (the mechanism of the comments and the pull
  request this run made).
- SF-ROUTE-NOT-BUILT-1 folded in: `Select-SfWorkType` never counts a
  not-built type as one the owner can accept. Only not-built types: "The
  factory cannot build this job yet.", and NeedsOwner is false.

**Tests.** `tests/unit/Route.Tests.ps1` (new, 49): each kind of builder (the
first cloud builder, the next one, the PC builder for size L, each need, a
risky path, a layer-2 path, a risk label), the shared limit, every Not known
input, and the not-built cases. `tests/unit/StepTable.Tests.ps1`: the old
"no work type label: Not known" row rewritten to the new rule, with a comment
that says why, and a new Describe for the route step (chosen, the pause, the
owner's label wins, the waits, eight unreadable documents, a worker that
runs). `tests/unit/Coordinator.Tests.ps1`: a new Describe with the model of
GitHub (it now gives a file with its type and encoding, and can list a new
work type label late): routing in one run, the owner's label, an item file
missing on main, no size label, a failed read of the item file, a label
listed late, and kill and resume before each of the 8 writes with the comment
lock and each of the 6 with `-Lock none`. The model's call limit stays on.

**Mutation checks: 38 applied, 38 caught**, each run with a 7 minute limit
and the file restored in a `finally`: two size labels; the size label's case;
one item file named; the item file read for that path; the item file not on
main; the risk label; two lines of one kind; no Paths line read as no risky
path; an empty path; a pattern in Paths; the settings needed; the
classifier's answer; no Needs line read as none; the fixed need words; none
stands alone; the pc-tools need; the local-suite need; no running counts
read as none; a fenced line; a not-built type needs no acceptance; only
not-built says the factory cannot build it; the owner's label never replaced;
no route while a worker runs; the key form; the reason needed; the owner
answer is a boolean; the owner wait from needsOwner; not-known waits for the
owner; the status shows the routed type; the result's case; the route label
action; an item read failure is a failed read; the reader passes routing; the
item file read only with no label; the label listed check; the label
recorded; the settings passed to the run; HTTP 404 is found false.

**Read in factory-sandbox (no write, no run).** Job 41's item file names its
one file in a plain sentence and has no Paths or Needs line, and the job had
no size label. With this branch the coordinator would make such a job wait
for the owner with "Not known: the job ticket has no size label." The
sandbox registry has the Claude cloud builder on and accepted at order 20:
a size S or M job with no risky path and no needs goes to it, not to the PC
builder.

**Left, each its own item.** SF-ROUTE-INPUTS-1 (nothing writes the size label
or the two lines yet); SF-ROUTE-RISK-LABEL-1 (nothing writes a `risk:` label,
so a job on a risky path gets no security reviewer); SF-ROUTE-PIN-1 stays
open for the false reasons when the label's type cannot take the job.

## Review round 1 (2026-11-29)

The independent review of 2a88af4 said FIX FIRST.

- **MUST FIX: a Paths entry in a form the classifier does not read counted
  as not risky.** Measured by the reviewer: `.github/workflows/ci.yml` in
  backticks, a folder `infra` or `.github`, and `src/../infra/main.bicep`
  each sent a risky job to the Copilot cloud agent. Fixed, fail closed: one
  pair of surrounding backticks and one trailing `/` come off; what is left
  must be letters, digits, `.`, `_`, `-` and `/`, with no empty, `.` or `..`
  segment, or the fact is Not known and the job waits for the owner. An entry
  was risky when the entry itself, or `<entry>/x`, was on a risky path. The
  re-review below found that this rule missed a folder deeper above a risky
  pattern, and replaced it. Design section 7, section 4 and the backlog
  README template say so.
- **NOTE: `size:s` said "the job ticket has no size label".** Fixed: a size
  label that is not S, M or L says "Not known: the size label of the job
  ticket is not S, M or L."

Tests added in `tests/unit/Route.Tests.ps1` (now 67): a risky path in
backticks; a plain path in backticks; four folder forms (`infra`, `.github`,
`infra/`, `.github/` in backticks); a folder with no risky path; a file on a
pattern that matches only that file; and Not known for a `..` segment, a `.`
segment, a leading `/`, an empty segment, a backslash, a space, quotes, one
backtick, two pairs of backticks and a backtick inside. The three pattern
cases now give the one new sentence. The two size cases give the new size
sentence.

Mutation checks: 11 applied, 11 caught: backticks come off; an inner
backtick refused; a trailing slash comes off; safe characters only; an empty
segment refused; `.` and `..` segments refused; a `..` segment refused; a
path under a folder counts; the entry itself counts (it survived first, and
the new test on a file-only pattern catches it); a refusal stops routing; an
unknown size label says so.

## Re-review (2026-11-29)

The re-review of 2af4cf9 said FIX FIRST.

- **MUST FIX: `<entry>/x` caught only a risky pattern that starts right under
  the folder.** With the sample settings, `src`, `src/SoftwareFactory` and
  `src/SoftwareFactory/Private` chose the Copilot cloud agent, though
  `src/**/external/**` lies under each; `infra` with `infra/*.bicep` did the
  same. Fixed in `Test-SfRouteEntryRisky`, fail closed, segment by segment,
  with case ignored. The literal head of a risky pattern (both lists) is its
  segments before the first segment that holds `*`, `?` or `[`. An entry is
  risky when (a) it is on the pattern, (b) it is on the pattern with `/x`
  added, (c) its segments are a prefix of the literal head, or (d) the head's
  segments are a prefix of the entry and the pattern goes on with a pattern
  character. So with `src/**/external/**` every entry under `src` is risky,
  and a pattern with no literal head (`**/secrets/**`, `*.pem`) makes every
  entry risky. That is strict on purpose; design section 7 says so.
- **NOTE: a segment that ends in `.`** (`infra./main.bicep`, `docs/a.`) is
  now Not known, with `.` and `..`.
- **NOTE: a look-alike letter outside ASCII and a full-width slash** are
  Not known; tests now hold both, and a full-width letter.

Tests added in `tests/unit/Route.Tests.ps1` (now 89): `src`,
`src/SoftwareFactory`, `src/SoftwareFactory/Private` and
`SRC/softwarefactory` go to the PC builder; `infra` with `infra/*.bicep`,
`infra/modules` with `infra/*/main.bicep` and `config/app` with
`config/**/secret.json` go to the PC builder (each case first proves that the
path and `<path>/x` checks miss it); `docs`, `docs/backlog` and
`docs/backlog/` still go to the cloud builder; `infrastructure` and a sibling
folder of a head are not risky; `**/secrets/**` and `*.pem` make an entry
risky; one case for each of rules (c), (c) with case and (d) with case that
only that rule decides, and a route check for rule (a); Not known for a segment that ends in `.`, a
last segment that ends in `.`, a look-alike letter, a full-width slash and a
full-width letter. The default test paths moved out of `src/`, because
every entry under `src` is now risky with the sample settings.

Mutation checks: 14 applied, 12 caught, 2 equivalent.
- Caught: (a) and (b) removed; (c) removed; the (c) prefix compare; (d)
  removed; the (d) head compare; the head stops at a pattern character; the
  case in (c); the case in (d); both lists read; the entry rule used; a
  segment that ends in a dot; ASCII letters only. (a)+(b), (c) and the case
  in (c) survived first; the new "only rule" cases catch them.
- Equivalent, (b) alone removed: with (a), (c) and (d) in place, an entry
  whose `<entry>/x` is on a pattern is either a parent of a literal pattern
  (c), on or under it (a), or a path whose segments meet the literal head
  ((c) or (d)). No answer changes, so no test can tell.
- Equivalent, "goes on" removed from (d): for a pattern with no pattern
  character, the head is the whole pattern, and an entry under it is on the
  pattern by (a). No answer changes.
- Equivalent, found in the second re-review: (a) alone removed. A literal
  pattern also matches every path under it, so (b) holds; for a pattern with
  a pattern character, (c) or (d) holds. No case is decided by (a) alone.

Second re-review: SHIP on 9fa86ac. Notes:
- The "only rule (a)" case was misnamed. It is renamed above.
- The head stops at `[`, but the glob reads `[` as itself. This makes routing
  stricter, never weaker, so it is left as it is.
- Found before this branch: the settings reader accepts `!infra/**` and
  `src/{a,b}/k.ps1`, and the glob reads `!`, `{` and `,` as plain characters.
  This is filed as SF-RISKY-GLOB-1.
