# SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1: a bootstrap pull request of an earlier run is not called a stranger's when the plan grew

**OPEN.** Filed 2026-12-16 by SF-COPILOT-AGENT-START-BOOTSTRAP-1. Kind: code.

> **Open board** | Stage 1: pieces | 71 | **SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1** | **A bootstrap pull request from before the Copilot start environment was ready is reported as not the bootstrap's** |

## What is wrong

The bootstrap vouches for an open pull request from `factory/bootstrap` only
when its files are exactly the files that the plan of this run makes
(`Test-SfBootstrapPullRequestOwn`). Since SF-COPILOT-AGENT-START-BOOTSTRAP-1,
the plan depends on the environment `factory-copilot-start`. A run before the
owner made the environment opens a pull request with no Copilot start files.
After the owner makes it, the next run plans the workflow, the scripts and
the module copy. The open pull request lacks them, so the run stops and says
that the bootstrap did not make it, or that it changed after. Both are wrong.
A newer factory commit of the module copy has the same effect.

SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 (2026-12-16) has the same effect: a
bootstrap pull request that a factory before it opened holds no start,
status or stop script, and the next plan holds the scripts of each work
type that has templates. A new template in the factory does the same.

docs/owner-actions.md, action 17, step 7, tells the owner to merge or close
the open bootstrap pull request first. The stop words still say the wrong
cause.

## What it must prove

- A test: an open pull request that holds exactly an earlier plan of the
  bootstrap, with fewer files than this plan, gets words that say so. The
  words say what to do: merge it, then run the bootstrap again.
- A pull request with a file that no plan of the bootstrap makes, or another
  text, is still refused as before (the security pass of SF-BOOTSTRAP-1).
- A mutation check for each rule.
