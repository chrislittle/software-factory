# SF-CI-DOT-ACTION-CHANGED-1: a step can change a ./ action before it runs

**OPEN.** Filed 2026-12-25 by SF-CI-CALLED-FILES-1. Kind: code, after a decision of the owner.

> **Open board** | Stage 1: pieces | 113 | **SF-CI-DOT-ACTION-CHANGED-1** | **The guard reads a ./ action from the commit, and a step can put another file in its folder before the action runs** |

## What it is

GitHub reads an action with `./` from the checked-out files, not from the
commit ("a path in the runner's checked-out workspace", Workflow syntax,
`jobs.<job_id>.steps[*].uses`, read 2026-12-24 from the page source). The
guard reads the file at the commit. SF-CI-CALLED-FILES-1 refuses the case that
a workflow shows: `actions/checkout` with `repository`, `ref` or `path` in the
same job. These ways stay open:

- a `run` step that writes the `action.yml` of the folder;
- another action, a cache or an artifact that writes there;
- on a runner whose file system does not see case, two folders of the repository whose names
  differ only in case.

A branch that does this can also write `npm test || true`, which the guard
does not see. So this gives a branch no new power today. The security
reviewer's agent definition names it.

The strict fix: the guard refuses each `./` action and accepts only `$/`,
which GitHub reads at the commit. **The cost:** a target with a `./` action
gets no merge until the owner changes each one. GitHub Enterprise Server does
not have `$/`. This changes what a target may do, so the owner decides.

## What it must prove

- The owner's answer is in the design.
- If the answer is the strict fix: a whole guard test for `./` in the CI
  workflow, in a called workflow and in an action, each refused with the way
  out, and the same text with `$/` allowed.
- A `./` call of a reusable workflow stays allowed, because GitHub reads it
  from the commit of the caller.
- The bootstrap, the readiness check and the agent guide say the same.
- A mutation check of each new rule.
