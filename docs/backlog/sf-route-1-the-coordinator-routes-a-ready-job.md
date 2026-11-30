# SF-ROUTE-1: the coordinator routes a job at Ready that has no work type label

**OPEN.** Filed 2026-11-29 by the session that runs the sandbox flows. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-ROUTE-1** | **A job at Ready with no work type label waits for the owner: the coordinator does not choose a work type** |

## What is wrong

Measured 2026-11-29 in `factory-sandbox`: the coordinator cloud scheduled task
ran on job 41 at Ready with no `worker:<type>` label. It made the job wait for
the owner with "Not known: the job ticket has no work type label." The session
added the label by hand, and then the line ran.

Routing exists (`Select-SfWorkType`, design section 7, SF-REGISTRY-1), but
nothing calls it. The step table at Ready reads only a work type label that
somebody else set.

This item folds in SF-ROUTE-NOT-BUILT-1: a job that only a not-built work type
can take says "The job waits for the owner", though no owner can accept a
not-built type (design section 14.7).

## What to build

- At Ready with no work type label, the coordinator gives `Select-SfWorkType`
  what the job ticket and its item file say: the size label, a risky path
  (from the item's paths and the settings file's risky paths), and the needs
  the item names.
- A fact the coordinator cannot read is Not known: the job waits for the
  owner, never a guess.
- On a chosen type, the coordinator writes the one `worker:<type>` label, and
  the next step starts the builder as before.
- A work type label that is already on the job (the owner's pin,
  SF-ROUTE-PIN-1) is never replaced.
- No usable type: the job waits with a true sentence. Only not-built types
  can take it: the sentence says the factory cannot build it.

## What it must prove

- Tests first: routing to each kind of builder (the PC builder for a risky
  path, a PC tool, a local suite run and size L; the cloud builders for size S
  or M); the owner's label wins over routing; each Not known input (no size
  label, two size labels, no item file, the item file not on main, no Paths
  line, no Needs line, a wrong word, no settings) makes the job wait for the
  owner; only not-built types gives the sentence of SF-ROUTE-NOT-BUILT-1.
- A kill-resume test at the label write, with the comment lock and with
  `-Lock none`: one end state, one work type label, one builder start.
- A mutation of each new rule fails its test. Every fake that a loop calls
  has a call limit, and every mutation run has a time limit.
- In `factory-sandbox`, by reading only: what a job like job 41 would get.
