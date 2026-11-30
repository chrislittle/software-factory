# SF-READY-PROOF-1: the readiness check reads what the branch rules ask, and the merge command names who wrote each proof

**DONE 2026-11-30.** PR: feat/sf-ready-proof-1. Filed 2026-11-30 from the independent security review (findings SR-01, SR-02 and SR-12). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READY-PROOF-1** | 2026-11-30. **The readiness check reads what the branch rules ask and checks the reviewer's account; the merge command names who wrote each proof, merges only the job's own branch, and says if main moved** |

## What it is

Three findings of the independent security review:

1. **SR-02, part 1.** `Test-SfFactoryReady` said "Branch protection: Passed"
   when the classic endpoint answered HTTP 200, or when the rulesets endpoint
   listed any one rule. A ruleset that only blocks the deletion of main
   passed.
2. **SR-01, part 2.** Every role posts as the owner's account today. The
   readiness check said nothing about it, and the merge command printed only
   "The guard allowed the merge". The owner, who presses merge, could not see
   who wrote the review.
3. **SR-12.** The merge proof binds the records to the head commit, not the
   job ticket to the pull request. A wrong pair of numbers writes the labels
   of the wrong job. Also, main can move between the guard's read and the
   merge call.

## What it must prove

- Pester cases with answers shaped from GitHub's REST pages: a ruleset that
  only blocks deletion, a pull request without the status check `CI result`,
  and the full set. Only the full set is Passed; the others are Missing and
  name each rule.
- A readiness case: the bootstrap's own trusted sources (the owner's login
  through `claude`) make "Reviewer identity" Missing; a reviewer GitHub App
  that no builder uses makes it Passed.
- Merge command cases: each proof line names the account, the GitHub App and
  the link; a warning line for a shared account and none for an App account.
- Merge command cases: another head branch, and a head repository that is not
  the target, are refused with no write.
- Merge command cases: the merge commit's parent on main is compared with
  `mainHeadCommit`; a failed read is Not known.
- A mutation for each new rule, each caught.

## Done (2026-11-30)

**What changed.**

- **Branch protection reads what the rules ask (SR-02).** `BranchProtection.ps1`
  reads three needs from each read: a pull request before each merge, the
  status check `CI result`, and a block on force pushes. Classic:
  `required_pull_request_reviews`, `required_status_checks` (`contexts` or
  `checks`), `allow_force_pushes.enabled`. Rulesets: types `pull_request`,
  `required_status_checks` (its `required_status_checks` list) and
  `non_fast_forward`. A need counts from either read. The joined answer is
  protected (all three), incomplete (a rule without one or more, each named),
  not-protected (no rule in either read) or not-known. The field names come
  from GitHub's REST pages "Get branch protection" and "Get rules for a
  branch", read 2026-11-29. The boundary now reads every page of the ruleset
  rules (per_page 100, at most 10 pages; ten full pages are Not known). The
  readiness check says Missing for an incomplete rule; the bootstrap's Your
  actions line names the missing rules too (the sibling reader of the same
  answer).
- **Reviewer identity (SR-01, part 2).** The readiness check has an eighth
  line, "Reviewer identity": Missing when the settings file has no reviewer or
  no security reviewer source, or when such a source uses a login of
  `Get-SfOtherRoleLogin` (each owner, `github-actions[bot]`, each coordinator
  login; the compare ignores case, as the guard's does). The bootstrap's own
  sources (the owner through `claude`) are Missing.
- **The merge command names each proof (SR-01, part 2).** Before the merge
  call it prints the review, the security pass and the layer-2 scan record
  on the head commit, each with its verdict, account, GitHub App and link,
  from the one record reader (`Get-SfJobRecord`); and the CI result with the
  GitHub App of its check runs and the run's link (a check run has no
  account). A record whose account a builder or the coordinator can also use
  gets one more line. No guard refusal changed; a test proves the guard still
  refuses the shared review when the factory merges by itself.
- **The job's own branch (SR-12).** The merge command refuses unless the
  pull request's base repository is the target, its head branch is
  `factory/job-<Job>` (with case) and its head repository is the target (no
  fork). It refuses before any other gate, for an open or a merged pull
  request. A missing field is Not known.
- **The main it merged onto (SR-12).** After a merge call that merged, the
  merge command reads the merge commit (`Get-SfCommitParent`, a GET in the
  boundary) and compares its parent on main with `mainHeadCommit`. The page
  gives no order of the parents, so the parent on main is the one that is not
  the head commit; the task asked for the first parent, and this reading is
  the same for a merge and a squash and needs no order. A failed read, or not
  one such parent, is Not known. It changes nothing.
- `docs/design.md` sections 5 (Merging, The merge command) and 13 (Branch
  protection, The readiness check), and `docs/user-guide.md`, say the new
  rules.

**Tests.** New `tests/unit/BranchRules.Tests.ps1` (29 cases) on five
fixtures in `tests/fixtures/branch-protection/`, shaped from the REST pages
(each file says so; no sandbox answer is recorded). `FactoryReady.Tests.ps1`:
branch protection Passed and Missing words, and seven reviewer identity
cases. `MergeCommand.Tests.ps1`: the proof lines, the warning for a shared
account and none for an App account, a record on an older commit, the guard's
refusal unchanged, four other head branches, a fork, another base
repository, three Not known shapes, a merged pull request of another branch,
the parent compare (moved main, either order, squash, three Not known cases,
no read after a refused merge), and the boundary read. Two old
`InstallNovice.Tests.ps1` cases and two exact line tests in
`MergeCommand.Tests.ps1` were rewritten to the new rule, each with a comment.

**Mutation checks: 33 applied, 33 caught.** M01-M03 the classic needs; M04-M06
the ruleset needs; M07 a missing need still protected; M08 an unknown need
read as there; M09 a need from both reads only; M10 one page only; M11 ten
full pages read as complete; M12 the classic body not passed (survived at
first: a test through gh with the full classic rule was added, then caught);
M13 incomplete read as Passed; M14 the bootstrap's incomplete words; M15 the
shared login not checked; M16 the compare with case; M17 a lacking kind not
checked; M18 unread settings read as Passed; M19 the head branch not checked;
M20 the branch compared without case; M21 the fork not checked; M22 the base
repository not checked; M23 and M24 a missing head repository or branch not
Not known; M25 no warning line; M26 a record on another commit counted; M28
any parent read as main; M29 the head not left out; M30 two parents on main
read as one; M31 a failed read not Not known; M32 no read after the merge;
M33 and M34 the boundary's checks of the parents answer.

**Found on the way, each filed.**

- SF-READY-BYPASS-1: who may bypass the rules (`enforce_admins`, ruleset
  bypass actors) and which GitHub App must report `CI result` are not read.
  The review asked that only the merge identity may bypass; that identity
  does not exist yet.
- SF-READY-RULES-PROBE-1: the rule reader is tested on answers shaped from
  the documentation only; real answers from a public sandbox are to record.
- SF-MERGE-PARENT-PROBE-1: the merge call sends no `merge_method`, and the
  page gives no default. A rebase merge would make the parent line say main
  changed when it did not.
- A trap met twice here: `$x = if (...) { $list }` unrolls a list of one item
  to the item, so a ruleset with one status check and a squash merge with
  one parent read as "not a list". Both places use a plain assignment now,
  and the tests have a one-item case for each.

**Review round 1** (sf-reviewer SHIP, sf-security-reviewer CLEAN). Three
fixes:

- The fixtures and `BranchRules.Tests.ps1` used a real-looking GitHub App id
  as `app_id` and `integration_id` (hard rule 11). Each is now the
  placeholder 12345. The tests read the context, not the id.
- The shared-account warning of the merge command ignores case, and no test
  held it (the reviewer's `-ccontains` mutation survived). A new case uses
  the review account `Contoso-Owner` and the owner `contoso-owner`. Mutation
  M35 (`-ccontains`) applied, caught. Total: 34 applied, 34 caught.
- SF-READY-RULES-PROBE-1 now says that the paging trusts per_page=100, and
  that the probe records a paged answer.
