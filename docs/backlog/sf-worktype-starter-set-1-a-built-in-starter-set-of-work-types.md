# SF-WORKTYPE-STARTER-SET-1: the install gives a small built-in starter set of work types whose scripts all exist

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 13). Kind: design and code.

> **Open board** | Stage 1: pieces | 54 | **SF-WORKTYPE-STARTER-SET-1** | **The catalogue names 54 scripts in 18 entries, 12 of the scripts exist, and the install copies none** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 13) found
that the work-type catalogue has 18 entries that name 54 scripts (`main` at
c2fc9f2). 12 of the scripts exist, and the install copies none. So a new
install has a registry whose work types cannot start a worker (finding 2).

SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 makes the install write the scripts, and
SF-WORKTYPE-SCRIPTS-ROLES-1 covers roles with no start record. No item
makes the set small enough to prove.

## What to do

- Choose a starter set: the fewest work types that move one job from a job
  ticket to a merge (a builder, a reviewer, a decider), each with all its
  scripts.
- Make the install write only the starter set, unless the owner adds more.
- Mark each other catalogue entry "to prove" until its scripts exist and a
  probe passed (SF-REGISTRY-PROOF-1).

## What it must prove

- A unit test: each script that a starter set entry names exists in the
  module.
- A unit test: a new install's registry holds only the starter set.
- The first end-to-end run of SF-FLOWS-1 uses only the starter set.
