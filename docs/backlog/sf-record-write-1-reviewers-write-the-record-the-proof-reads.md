# SF-RECORD-WRITE-1: the reviewers write the record line the merge proof reads, and the security reviewer gives CLEAN

**DONE 2026-12-05.** PR: feat/sf-record-write-1. Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RECORD-WRITE-1** | 2026-12-05. **Each reviewer posts its own record with the record line of its start record, and the security reviewer says CLEAN** |

## What it is

SF-MERGE-PROOF-1 reads a review, a security pass or a layer-2 scan record
from a comment on the job ticket (design section 5, How the coordinator
builds the merge proof). The first line is `Verdict: <verdict>`, and one line
is `<!-- software-factory:record kind=<kind> commit=<commit id> -->`.

Two things do not match it yet:

- No reviewer, security reviewer or coordinator writes the record line. The
  agent templates of the bootstrap
  (`src/SoftwareFactory/Templates/bootstrap/agents/`) give only the verdict
  line, and no part posts the report to the job ticket.
- The security reviewer's template gives `Verdict: SHIP` or
  `Verdict: FIX FIRST`. The guard accepts a security pass only when its
  verdict is exactly `CLEAN`. So a correct security pass is refused.

Decide who posts each record (the coordinator from the worker's report, or
the worker itself), and make the security reviewer's words and the guard's
`CLEAN` one word. SF-SCAN-RECORD-1 and SF-VERDICT-SOURCE-1 may change the
record form; this item makes the writers match whatever form they leave.

## What it must prove

- A test that the record the coordinator posts is read back by
  `Get-SfMergeProofRecord` as the right kind, verdict and commit.
- A test that a security pass with no findings reaches the guard as `CLEAN`.
- The bootstrap's agent templates and the factory's own agents say the same
  first line, and a test holds them together.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: the security reviewer template writes `Verdict: SHIP` and no template writes the record line. The review asks for one contract test that builds a reviewer comment from the template's own words and gives it to `Get-SfJobRecord` and the guard, so a template and its reader cannot drift (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

Added by SF-GAMING-REVIEW-1, 2026-12-04: the review record also carries one
line `Gaming: solves the problem` or `Gaming: games the checks` (design
section 5, The gaming answer). The bootstrap's reviewer template writes it
as the third line of the report. The part that posts the review record must
keep that line, and only one such line, in the same comment as the verdict
and the record line.

## Done (2026-12-05)

**The decision** (design section 5, Who writes each record). The reviewer
posts its own review record, and the security reviewer its own security
pass, with its own identity. The coordinator never posts a record and never
copies a worker's report into one. A record with the coordinator's login is
refused when the factory merges by itself (SF-VERDICT-SOURCE-1), a
coordinator source that can write a review joins two roles, and a builder in
a cloud scheduled task posts as a coordinator source today
(SF-COORDINATOR-SOURCE-1). The reviewer's own GitHub App (SF-REVIEWER-APP-1)
works only when the reviewer posts.

**What changed.**

- `RecordComment.ps1` (new): `Get-SfRecordVerdictText` and
  `Get-SfRecordPassVerdict` hold the verdict words (SHIP, CLEAN, FIX FIRST);
  `New-SfRecordLine` writes the record line; `ConvertTo-SfRecordComment`
  builds a record comment from a report and refuses a verdict outside the
  kind's two words, a review with no `Gaming:` line, two `Gaming:` lines, a
  `Gaming:` line with other words, a report with a record line already, or
  a record line of another kind.
- The start record of a reviewer and a security reviewer with a start
  commit has `Record line: <record line>`. The reviewer copies it as the
  last line of its record.
- The guard, the step table (`ConvertTo-SfStepVerdict`) and the merge
  command take the pass words and the record line from those functions.
- The bootstrap's reviewer and security reviewer agents: post the report as
  one comment, the record; the security reviewer's first line is
  `Verdict: CLEAN` or `Verdict: FIX FIRST` (CLEAN with no finding); the last
  line is the record line; post once, never edit, no end record after it.
  The security reviewer agent's description says CLEAN.
- The factory's own security-review skill starts its report with
  `Verdict: CLEAN | FIX FIRST`, the same first line.
- `docs/design.md` sections 4, 5 and 13; `docs/architecture.md`; a note in
  SF-SCAN-RECORD-1, which keeps the layer-2 scan record.

**The comment shape a reviewer posts** (for SF-WORKER-START-PC-1):

```
Verdict: SHIP | FIX FIRST           (security reviewer: CLEAN | FIX FIRST)
What "done" means: checked, <n> sentences | What "done" means: Not known
Gaming: solves the problem | Gaming: games the checks   (exactly one line)
<one line for each finding>
<!-- software-factory:record kind=<reviewer|securityReviewer> commit=<start commit> -->
```

Posted once, never edited, from the account of the reviewer's trusted
source (login and GitHub App) in main's settings file.

**Tests.** `tests/unit/RecordWrite.Tests.ps1` (46): the words, the start
record's record line, the templates and the factory's own skills against
the guard's words, the writer's refusals, and the contract: a record built
from the template's own words and the start record's own line goes through
`Get-SfMergeProofRecord`, `Get-SfMergeProofGaming`, `Get-SfJobVerdicts`,
`Get-SfJobWorkers` and the guard (allow; FIX FIRST and games the checks
refused; a security pass with no finding reaches the guard as CLEAN; with
`factoryMergesByItself`, a record from a reviewer GitHub App counts and one
from the coordinator's account does not). `Bootstrap.Tests.ps1` now asks
CLEAN of the security reviewer.

**Mutation checks: 20 applied, 20 caught.** M1 the writer takes any verdict
word; M2 two Gaming lines; M3 a review with no Gaming line; M4 other Gaming
words; M5 a report with a record line; M6 a record line of another kind; M7
the record line first; M8 a short commit in a record line; M9 SHIP passes
both kinds; M10 no record line in the start record; M11 the review kind for
the security reviewer; M12 the guard passes SHIP for a security pass; M13
the guard's review word from elsewhere; M14 the step table reads SHIP as a
security pass; M15 the security template says SHIP; M16 the skill keeps
`Security: CLEAN`; M17 the template loses "Copy it exactly"; M18 the agent
description says SHIP; M19 the merge command's security word; M20 the merge
command's record line kind (M19 and M20 caught by MergeCommand.Tests.ps1,
the rest by RecordWrite.Tests.ps1).

**Left, each already filed.** Whose account posts a PC reviewer's report:
SF-WORKER-START-PC-1, with SF-REVIEWER-SOURCE-MATCH-1. The end record with
`failed` for a reviewer that cannot give a verdict: SF-REVIEWER-END-RECORD-1.
Whether the Claude Code footer counts as an edit: SF-FOOTER-EDIT-PROBE-1.
The layer-2 scan record: SF-SCAN-RECORD-1. A record in a real run:
SF-FLOWS-1.

**`ConvertTo-SfRecordComment` has no caller in `src` yet.** It is kept for
the part that posts a PC reviewer's report (SF-WORKER-START-PC-1), so that
part and the record reader share one form. The design says that no part
calls it yet.

**Review round 1 (FIX FIRST), and what was done:**

- MUST FIX 1, a reviewer that reads only a pull request (Copilot code
  review) has no path to a record. Design section 5, Who writes each
  record, now says so: its review never counts, and its job waits at
  Review. Filed SF-PR-REVIEW-RECORD-1 (open, with its board line and What
  it must prove). The path is not built.
- MUST FIX 2, the templates told a reviewer to avoid the coordinator's
  account, while the default install gives both one account until
  SF-REVIEWER-APP-1. Both templates now say: post it yourself, with the
  account that your session runs as; the coordinator never posts a record
  for you. The design says the same. A test asserts the new sentence and
  that the old one is gone. The factory's own agents and skills have no
  such sentence (searched `.claude/`, `AGENTS.md`, `CLAUDE.md`).
- Note, "the line after `Record line:`": now "the text after
  `Record line:` on that line of the start record", in both templates and
  the test.
- Note, the record line in the start record may be hidden on GitHub's page:
  not verified. Kept as plain text (a code span would put backticks in the
  text that the reviewer copies, and the reader takes a record line only as
  the whole trimmed line). The code comment, the design and both templates
  say that the reviewer reads the raw text of the start record.
- Note, the design's list of the writer's refusals now names a record line
  of another kind.
- Note, `ConvertTo-SfRecordComment` has no caller: kept for the PC branch,
  said above and in the design.
- The two sentences in design section 4 stay: section 4 lists the lines of
  the start record, and the record line is a new one. They are one small
  change.

Mutation check of the new test rule: the old sentence put back in
`reviewer.md` makes the template test fail (1 applied, 1 caught).

Full suite after review round 1: 3941 passed, 0 failed.
