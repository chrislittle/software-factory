# SF-SECURITY-REVIEW-1: an independent review of the whole design and every flow for security and good engineering practice

**DONE 2026-11-29.** PR: docs/sf-security-review-1. Filed 2026-11-29 at the owner's request. Kind: review and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-SECURITY-REVIEW-1** | 2026-11-29. **An independent reviewer read the whole factory, and each of its 15 findings has a work item** |

## What it is

The owner asked, on 2026-11-29: when the guard proof (SF-COORDINATOR-GUARD-1),
the identities for each role (SF-VERDICT-SOURCE-1) and routing (SF-ROUTE-1)
are merged, the build session reviews the whole design and every flow, so
that the factory follows good security practice and good engineering
practice. The owner is not a programmer, so the result must be explained in
plain words.

A separate reviewer that built none of the factory does the review. It looks
at the factory as one system:

- Security: each identity and what it can do (least privilege), separation of
  duties between the builder, the reviewers, the coordinator and the merger,
  each key and token and where it lives, what a stranger, a fork pull request,
  an edited issue or a misbehaving model can do, the guard and the merge path,
  the local control panel, the workflows and their tokens, the supply chain
  (pinned actions, the pinned PowerShell, the module copy in a target).
- Engineering practice: tests and mutation checks, review and the security
  pass, failure handling and Not known, how a change is made and released,
  how easy the factory is to read, keep and change.

Each finding is fixed and tested, or filed as its own item. A design change
goes into docs/design.md first.

## What it must prove

- The review report, with each finding and what happened to it.
- Each fix with its test and mutation check.
- A plain-words summary for the owner: what is safe, what is not yet, and
  what each open risk means for the factory.

## Done (2026-11-29)

A separate agent on Fable 5.2, which built none of the factory, reviewed
`main` at commit c6d8760. Its report is saved as
[`docs/reviews/2026-11-30-security-and-engineering-review.md`](../reviews/2026-11-30-security-and-engineering-review.md),
with light edits only: the local paths of its scratch files are removed. The
report holds the plain-words summary for the owner, the ranked findings, what
it checked and found clean (the full suite, ten mutation checks, a taint fuzz
of the app page, raw HTTP probes of the control panel), the delivery options
and what it could not check.

No finding is Critical. Three are High, and they block a cut-over to a real
target: SR-01, SR-02 and SR-03.

### Where each finding went

| Finding | Severity | Work item |
|---|---|---|
| SR-01 one GitHub account signs every proof | High | Known: SF-REVIEWER-APP-1, SF-SECURITY-REVIEWER-APP-1, SF-COORDINATOR-SOURCE-1, SF-BUILDER-SOURCE-1, SF-ACTIONS-HOST-IDENTITY-1 (each has a "Found again" line). Part 2 (the readiness line and the merge command names who wrote each proof): SF-READY-PROOF-1. The README sentence: fixed here. |
| SR-02 GitHub does not enforce the guard; readiness passes on any rule | High | Part 1 (readiness reads the rules): SF-READY-PROOF-1. Part 2 (the merge identity is the one bypass actor): new, SF-MERGE-IDENTITY-BYPASS-1. |
| SR-03 a builder controls the reviewers' rule files; no floor of risky paths | High | The floor: SF-RISKY-FLOOR-1. Reviewers read their rules from `main`: new, SF-REVIEWER-RULES-FROM-MAIN-1 (the rules commit); the start script and sandbox run: SF-REVIEWER-RULES-CHECKOUT-1. |
| SR-04 untrusted text reaches workers; strangers start runs | Medium | New: SF-WORKER-UNTRUSTED-TEXT-1 and SF-STRANGER-RUNS-1. SF-SPEND-LIMIT-1 has a "Found again" line. |
| SR-05 every target runs the newest factory `main` | Medium | New: SF-FACTORY-PIN-1 and SF-TRUST-PATH-APPROVAL-1. SF-FACTORY-RELEASES-1 has a "Found again" line. |
| SR-06 the flow never ran end to end | Medium | Known: SF-RECORD-WRITE-1 (with the contract test), SF-ROUTE-RISK-LABEL-1, SF-ACTIONS-HOST-MERGE-1, SF-FLOWS-1 (each has a "Found again" line). The stall with no owner flag: SF-SECURITY-PASS-STALL-1. |
| SR-07 CI on Linux only; no test meets real GitHub | Medium | Known: SF-CI-WINDOWS-1, SF-TEST-SPEED-1, SF-MERGE-PROOF-SANDBOX-1 (with the replay check; each has a "Found again" line). |
| SR-08 AI-written and AI-reviewed, with no human reader | Medium | New: SF-HUMAN-SECURITY-READ-1, SF-SCOPE-FREEZE-1 and SF-GUARD-MUTATION-CI-1. SF-GATE-LIMITS-1 has a "Found again" line. |
| SR-09 one stalled connection blocks the control panel | Low | SF-APP-STALL-1. |
| SR-10 the launch token is in the command line and on the console | Low | New: SF-APP-LAUNCH-TOKEN-1. |
| SR-11 the REST boundary sends any POST path | Low | Known: SF-REST-POST-PATHS-1 (with `Invoke-SfGitHubCall`; "Found again" line). |
| SR-12 the merge proof does not bind the job ticket to the pull request | Low | SF-READY-PROOF-1. The race of the merge call is SF-MERGE-COMMAND-LOCK-1. |
| SR-13 the owner flag, the round and the work type are plain labels | Low | New: SF-OWNER-LABEL-RULE-1. |
| SR-14 `continue-on-error` and other limits of the CI result proof | Low | New: SF-CI-CONTINUE-ON-ERROR-1. |
| SR-15 two documents say things that are not true | Low | Fixed here. |
| Note: the page's policy allows inline script | Note | New: SF-APP-CSP-INLINE-1. |

### What changed in this branch

- `README.md` and `docs/user-guide.md`: "No AI model can open it" is now a
  true sentence. No AI model can change the guard's rules. Until the
  reviewer has its own GitHub identity, a worker can write the review that
  the guard reads (SR-15, SR-01).
- `docs/design.md` section 10: the factory repository is public since
  2026-11-29, and the three sandbox repositories are private. A new
  paragraph says what that changes for the factory's own CI (a fork pull
  request's run waits for the owner's approval) and issues (any account can
  open one, and no factory part reads them as jobs) (SR-15).
- 14 new item files, each with its board line and a "What it must prove"
  section, and a "Found again" line on 16 existing items.

The code fixes are in four other branches, each with its own builder:
SF-RISKY-FLOOR-1, SF-READY-PROOF-1, SF-APP-STALL-1 and
SF-SECURITY-PASS-STALL-1. Those builders file their own items.

Tests: no code changed, so no test was added. The gates Ledger,
FactoryWords, ProductNames, NoLiveIdentifiers, SourceHygiene and
ReadmeQuickStart pass, and the full suite passes. Mutation checks: 0
applied, 0 caught (documents only).

The review's section 4 recommends a delivery route (a signed desktop shell
around the same module, after one job runs end to end). That is the
owner's decision (design section 12): new, SF-DELIVERY-ROUTE-1.