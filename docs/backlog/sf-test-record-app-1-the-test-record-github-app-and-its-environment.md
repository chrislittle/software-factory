# SF-TEST-RECORD-APP-1: no target has the test record GitHub App, so the test record check stays off

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1. Kind: design, install and owner decision.

> **Open board** | Stage 1: pieces | 24 | **SF-TEST-RECORD-APP-1** | **No target has the GitHub App that posts the test record, so the test record check stays off** |

## What is wrong

Design section 5, The test record, The identity, and Not in the install
today. The post job of the test record workflow posts with an installation
token of a GitHub App of its own. Its key is a secret of a GitHub Actions
environment that only the default branch can use. No install makes that
App or that environment. On GitHub Free, environment secrets work only in a
public repository (docs.github.com, deployments and environments, read
2026-12-05), and every sandbox repository is private. So the bootstrap
writes no `testRecord` section and no `testRecord` source, and the check
stays off.

## What to build

- The owner's decision on the App and the plan (design section 12): a
  public sandbox, a paid plan, or another place for the key. Each choice
  with its cost.
- The steps of the agent guide that make the App and the environment, with
  the branch rule of the environment set to the default branch only.
- The bootstrap writes the `testRecord` section, with `testCommand` and
  `testPaths`, and proposes the `testRecord` source, only when the App and
  the workflow (SF-TEST-RECORD-WORKFLOW-1) are both in place.
- The readiness check says when a target has the section and no source, or
  a source and no section.

## What it must prove

- A test that the bootstrap writes the `testRecord` section and the source
  only together with the workflow and the App, never one without the other.
- A test of the readiness line for a section with no source, and for a
  source with no section.
- A measurement in the sandbox that a run of the workflow on a branch that
  is not the default branch cannot read the environment's secret.
- One mutation for each rule, each caught.