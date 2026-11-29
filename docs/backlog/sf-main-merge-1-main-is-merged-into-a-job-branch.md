# SF-MAIN-MERGE-1: when main moves, main is merged into a waiting job's branch

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: design and code.

> **Open board** | Open work | 50 | **SF-MAIN-MERGE-1** | **A job whose branch does not hold the newest main waits for the owner** |

## What it is

The guard merges only when main is merged into the branch (design section 5).
The step table has no row that merges main in. So when `CI result` passed and
main is not merged into the branch, the step table (SF-STEP-TABLE-1) sends
the job to the owner: "Main is not merged into the branch." After every merge,
each other job at CI reaches that state.

Options: back to the builder to merge main and run the suite; or the
coordinator merges main into the branch through the GitHub REST interface,
and CI runs again on the new head. A merge conflict needs the builder. The
row goes into `docs/design.md` first.

## What it must prove

- A job at CI whose branch does not hold main gets main merged in, and CI
  runs again on the new head; it does not wait for the owner.
- A conflict goes back to the builder with the conflict named.
- Kill-resume: a run stopped after the merge of main ends in one state.
