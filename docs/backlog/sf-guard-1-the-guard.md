# SF-GUARD-1: the guard refuses any job move without its proof for the exact commit

**DONE 2026-11-28.** PR: feat/sf-guard-1-the-guard. Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-1** | 2026-11-28. **The guard refuses a merge unless every proof is there, readable and for the exact head commit.** |

## What it is

Design section 5, "Merging", and CLAUDE.md hard rule 12. The guard is the
gate, whatever branch rules the target's GitHub plan enforces. Whether a plan
enforces branch rules on a private repository is not verified. It is plain tested code with no external call: it takes the proof as a
document (schema `guard-decision`, hard rule 1) and answers allow or refuse,
with each reason.

For a merge it checks, for the exact head commit:

- `CI result` passed on that commit;
- the review said SHIP on that commit, with the security pass where the
  settings file says a path is risky, and the layer-2 scan record where needed;
- main is merged into the branch;
- nothing on the job waits for the owner;
- the factory is not paused;
- main itself is green;
- the item is in the version being worked on, or has no version (section 8);
- merging is not stopped for a release (between the release security scan and
  the Release press).

A proof that is missing or could not be read is unknown, and unknown refuses
(hard rule 13). The decision names the commit id; the merge call must carry
that id.

## What it must prove

- One Pester test for each refusal above, and one for the allow, built with
  data that can disagree (two commits, an old SHIP on the earlier one).
- One mutation for each refusal: removing it makes its test fail.
- A proof for another commit than the head refuses.
- An unknown proof (CI status not readable) refuses, and the reason says
  "Not known", never "failed".
- The schema `guard-decision` with a sample, and a contract test.

## Done (2026-11-28)

**What was built.**

- `schemas/merge-proof.schema.json`: what the guard reads. The coordinator
  writes it. A null value means "could not read" (Not known). `found: false`
  means "read, and none exists". Every found record names its commit and its
  source (kind, login and GitHub App). The proof carries the target's settings
  document; the risky paths and the trusted sources come only from it (review
  round, below). Samples: `merge-proof.json` (allow) and
  `merge-proof.refuse.json`.
- `schemas/guard-decision.schema.json`: what the guard writes. `allow` has no
  reason and names a commit; `refuse` has every reason, each with a check
  code, an outcome (`refused` or `notKnown`) and a plain sentence. Samples:
  `guard-decision.json` and `guard-decision.refuse.json`, written by the guard
  from the proof samples.
- `src/SoftwareFactory/Private/guard/` (pure, no external call) and the entry
  point `Test-SfMergeAllowed -ProofJson <json>`, which gives the decision as
  JSON and never throws.
- The refusals, each for the exact head commit:
  - every `CI result` run on the head is completed with success; a commit can
    have two runs, and one failure or one unfinished run refuses; a run on
    another commit is not proof; no run refuses;
  - the review says exactly SHIP on the head commit, from a trusted reviewer;
  - when `Test-SfRiskyPath` says a changed path (or the old path of a renamed
    file) is risky, a CLEAN security pass on the head from a trusted security
    reviewer;
  - when the intake answer or a layer-2 scan path of the settings needs one, a
    CLEAN layer-2 scan record on the head from a trusted layer-2 scan record
    source;
  - the merge base of the head and main is the head of main;
  - no `factory:needs-owner` label (case ignored);
  - the factory is not paused;
  - every `CI result` run on the head of main passed;
  - the item's version is the version in work, or the item has none; a
    version that is not x.y.z digits is Not known and never goes into a
    sentence;
  - merging is not stopped for a release.
- Not known (hard rule 13): every proof that is missing, null or of the wrong
  type refuses with "Not known", never "failed". A merge proof version other
  than 1, a head commit that is not 40 lower-case hex characters, or text that
  is not a JSON object refuses with one reason and checks nothing else. A
  field the guard does not know refuses (no "override" or "confidence" can
  open it). An error nothing foresaw refuses as Not known.
- A record counts only from a trusted source of its own kind. This came from
  a security pass on another branch: a comment that says "Verdict: SHIP" from
  another account, or for another commit, must not count.
- Entries for both schemas in `docs/schema-changes.md`.

**Tests.** `tests/unit/Guard.Tests.ps1`, 106 tests. Each case starts from the
passing sample and changes one thing, and asserts the exact set of reasons
and the exact sentence. The data can disagree: four different commit ids (the
head, an older commit of the branch, the head of main, an older merge base),
two `CI result` runs on the head, and an old SHIP on the earlier commit. Every
decision is checked against the guard-decision schema. The contract test
checks that the guard answers each proof sample with the decision sample of
the same name.

**Mutation checks: 61 applied, 60 caught, 1 equivalent.** Each rule above was
broken alone, the guard tests run, and the file restored:

| Rules mutated | Result |
|---|---|
| CI result on the head: refusal removed; only the first run checked; unfinished allowed; a run on another commit counted; no run allowed; conclusion case ignored; unreadable read as passed; runs not a list allowed; status and conclusion types not checked (M01-M07, M50-M52) | all caught |
| Review, security pass and layer-2 records: each refusal removed; verdict not checked; verdict case ignored; commit not checked; none found allowed; unreadable read as passed; found, verdict and commit types not checked (M08-M17, M21, M22) | all caught |
| Risky paths: case kept; invalid pattern read as not risky; list items not checked (M18-M20) | all caught |
| Main merged in, waits for the owner, pause, main green, version, release stop: each refusal removed and each Not known turned into a pass; label case kept; main green read on the branch head (M23-M39) | all caught (M27 first survived; a test for a label list given as one text was added, then caught) |
| Head commit, commit id case, proof version, unknown field, allow without a head, catch-all, JSON list, bad JSON, pull request 0 (M40-M48) | all caught |
| Source: untrusted account accepted; record kind not checked; trusted entry of another kind accepted; account case ignored; whole trust check removed; missing source; trusted list unreadable or not checked; review checked as another kind (M53-M61) | all caught |
| M49: a run that is not a hashtable is not refused by its own check | equivalent: indexing it gives null, so the commit check gives Not known with the same reason |

**Found on the way.**

- The account alone cannot tell the reviewer from the owner: a routine posts
  as the owner's GitHub user. The guard now needs a trusted source of the
  right kind, but the writer of the proof sets the kind. SF-VERDICT-SOURCE-1.
- Nothing writes the merge proof yet, and the pause and the release stop have
  no home. SF-MERGE-PROOF-1.
- The security pass result and the layer-2 scan record have no fixed form.
  SF-SCAN-RECORD-1.
- `docs/design.md` section 5 and the schemas-and-contracts skill do not name
  the merge proof; both belonged to another open branch. SF-GUARD-DOCS-1.

**Review round (independent review: FIX FIRST, 5 to fix, notes).**

- MUST FIX 1, two risky-path matchers. The guard had its own `-like`
  matcher, which disagreed with the settings file's patterns
  (`src/**/external/**` did not match `src/external/a.ps1`). Fixed: the
  matcher is gone. The proof carries the settings document, the guard reads
  it with `Read-SfTargetSettings`, and calls `Test-SfRiskyPath` (the security
  pass joins both path lists, the layer-2 scan reads its own list), as the
  settings say. Tests: `src/**/external/**` against `src/external/a.ps1`,
  a pattern with brackets (`src/app[1]/**`) against `src/app[1]/x.js` and
  `src/app1/x.js`, a `./` path and a `\` path. A settings document the reader
  refuses is one Not known reason, and the checks that need it are not run.
- MUST FIX 2, a rename out of a risky path. Fixed: each changed file is
  `{path, previousPath}` and the guard asks about both paths. SF-MERGE-PROOF-1
  now says the writer must read GitHub's rename field and prove it with a
  sandbox rename (not verified from documentation here).
- MUST FIX 3, the pull request number. Fixed: null, missing, text, 0 or a
  number that is not whole refuses as Not known (`pullRequest` check); the
  tests assert the decision.
- MUST FIX 4, trusted sources from the proof writer. Fixed: they come only
  from the settings document; `trustedSources` in the proof is an unknown
  field and refuses. A record matches kind, login AND performedViaGitHubApp
  exactly (kinds `reviewer`, `securityReviewer`, `layer2ScanRecord`, as in
  `target-settings`). A SHIP from the trusted login with no GitHub App (the
  owner by hand) refuses.
- MUST FIX 5, an unsourced claim in a code comment about branch rules.
  Fixed: the comment now says what `docs/design.md` says.
- Notes, all done here: the unknown-field check compares names with their
  case; a field name given two times in one object anywhere in the proof
  refuses (measured: ConvertFrom-Json keeps the last value with no error,
  PowerShell 7.6.10); a pull request that changes no file is Not known;
  `docs/design.md` section 5 names the merge proof and says the guard runs
  again at the merge call (SF-GUARD-DOCS-1, closed in this branch).
- Mutation checks of this round: **32 applied, 32 caught** (N01-N32): the
  risky check, unreadable and empty changed files, the old path of a rename,
  path and old-path types, the layer-2 path need and intake need and each Not
  known, the settings not reported or not read through the reader, login,
  GitHub App and kind not compared, login case, the source shape, the trust
  refusal, the record kind, the pull request refusal and its range, the
  unknown-field case, duplicate names (removed, nested objects, case, lists),
  and each record refusal.
- Left open: the guard side of SF-SETTINGS-5 is done by this round; its
  registry points stay with that item.

**Re-review of the fix round: FIX FIRST, 1 must fix, fixed by the coordinating session.** Nothing said which commit the settings file is read from, so a pull request could write its own rules. The merge-proof schema and SF-MERGE-PROOF-1 now say: from main at `mainHeadCommit`, never the pull request's branch; SF-MERGE-PROOF-1 proves it with a test and a sandbox run.
