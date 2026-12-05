# SF-TEST-RECORD-SANDBOX-1: nobody has run the test record workflow in the sandbox

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1. Kind: probe. It needs SF-TEST-RECORD-WORKFLOW-1 and SF-TEST-RECORD-APP-1 first.

> **Open board** | Stage 1: pieces | 24 | **SF-TEST-RECORD-SANDBOX-1** | **Nobody has run the test record workflow in the sandbox, so its runs and its record are not measured** |

## What is wrong

SF-TEST-RECORD-WRITER-1 built the test record workflow's code and the
coordinator's dispatch from GitHub's documentation, with unit tests only.
These facts are not measured (design section 5, What writes it):

- which workflow file a dispatch to the default branch runs, and that the
  run's `display_title` is the `run-name` the coordinator looks for;
- that the list of runs shows a new run soon after the dispatch;
- that the environment keeps the App's key from a run on a job branch;
- that a dispatch and the run list work from each coordinator host.

## What it must prove

- One run in `factory-sandbox` with two branches: one whose new test fails
  on the merge base, and one whose new test passes on the merge base. The
  guard allows the first and refuses the second, and the step table sends
  the second back to the builder.
- The record of each branch comes from the trusted `testRecord` source, and
  a record that a builder posts for its own head commit does not count.
- A dispatch from each coordinator host, and the run found by its name.
- A run on a job branch that tries to read the environment's secret gets
  nothing.
- Each fact written into design section 5 with the date it was measured.