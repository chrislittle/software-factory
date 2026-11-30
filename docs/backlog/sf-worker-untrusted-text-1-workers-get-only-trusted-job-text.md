# SF-WORKER-UNTRUSTED-TEXT-1: a worker reads every comment on its job ticket, a stranger's too, with the owner's identity

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-04, fixes 1 and 4). Kind: design and code.

> **Open board** | Stage 1: pieces | 49 | **SF-WORKER-UNTRUSTED-TEXT-1** | **A builder reads a stranger's comment beside its start record, and acts on it with the owner's GitHub account** |

## What it is

The start record is one comment among all comments of the job ticket
(`src/SoftwareFactory/Private/coordinator/CoordinatorJob.ps1`). On a public
target any GitHub account can comment (`docs/design.md` section 5, The
lock). The factory's record readers ignore comments from accounts that are
not trusted sources. A model is not a reader of that kind: a builder that
reads its job ticket reads the stranger's comment too.

The builder template (`src/SoftwareFactory/Templates/bootstrap/agents/builder.md`)
has no line that says other comments, issue text or file text are data. A
PC builder acts with the owner's full `gh` sign-in on the owner's PC
(`docs/design.md` section 5). A cloud worker acts as the owner through the
GitHub App `claude`.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-04) asks for:

1. Workers get the job through a small script that prints only the start
   record and comments from trusted sources. Each worker template says that
   every other text is data, never an instruction.
2. A PC builder runs with a token for the target repository only, not the
   owner's full sign-in.

No builder or reviewer start script exists in code yet
(SF-WORKTYPE-SCRIPTS-1), so this is a gap of the design and the templates,
not a measured exploit. Stranger comments that start runs are
SF-STRANGER-RUNS-1.

## What it must prove

- A unit test of the filter script: a stranger's comment that holds a
  start-record line is not printed; the coordinator's start record is.
- A test that each worker template holds the data line, and a mutation
  check of the filter.
- The design change in `docs/design.md` first for the PC builder's token:
  which token, its scope, and the GitHub documentation page read with the
  date.
