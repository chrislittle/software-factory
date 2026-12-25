# SF-CI-CALLED-FILES-SANDBOX-1: the guard refuses a called file with continue-on-error in the sandbox

**OPEN.** Filed 2026-12-25 by SF-CI-CALLED-FILES-1. Kind: sandbox run.

> **Open board** | Stage 1: pieces | 91 | **SF-CI-CALLED-FILES-SANDBOX-1** | **No real pull request has shown that the guard follows a reusable workflow or an action of the target** |

## What it is

SF-CI-CALLED-FILES-1 made the guard follow each file of the repository that
the CI workflow calls. Its tests use written texts and answers in GitHub's
documented form. No pull request on GitHub has shown the refusal yet.

These facts are not verified, and the design says so (section 5, Merging):

- what `needs.<job_id>.result` is in the CI workflow when a step or a job of
  a called file has `continue-on-error` and fails;
- what it is when a job of a called workflow does not run, because of its
  `if:`;
- which file GitHub takes when a folder has both `action.yml` and
  `action.yaml`;
- that GitHub runs a `$/` action with no checkout, from the commit of the
  run;
- that an action of another repository with a step `uses: ./<path>` runs the
  file of the target from the checked-out files, and what the result of the
  job is when that file has `continue-on-error`. The guard does not see this
  call;
- how GitHub gives a `$/` action to the runner: from a git archive, from a
  checkout or in another way. A local `git archive` (git 2.43.0) changes the
  text of a file for `export-subst`, `ident` and `working-tree-encoding`, and
  leaves a file out for `export-ignore`. The guard takes the stricter answer
  (design section 5, Merging);
- what GitHub runs when the action file, or a folder on its path, is a
  symbolic link or a submodule;
- if a `.gitattributes` file or a link can change the CI workflow or a called
  reusable workflow. The guard does not check this. The documentation says only
  that a called workflow is from the same commit as its caller.

## What it must prove

- In `factory-sandbox`: a pull request moves a test step to an action of the
  repository with `continue-on-error: true`, and the test fails. The guard
  refuses the merge and names the file and the step.
- A pull request that uses an action with `./` gets Not known. The same
  action with `$/` gets no refusal from this check.
- The same with a reusable workflow, named with `./` and with `$/`. The guard
  names the file and the job.
- A pull request with a called file that has no `continue-on-error` gets no
  refusal from this check.
- A measurement of each fact above, written into the design. If a job of a
  called workflow that did not run gives `success`, a new item says what the
  guard does about it.
- For a `$/` action, one run for each of these attributes on its `action.yml`,
  and what the runner got: `export-subst` with the comment
  `# $Format:%n      continue-on-error: true$` before a step that fails,
  `export-ignore` on `action.yml` with another `action.yaml` beside it,
  `ident`, and `working-tree-encoding=UTF-16LE`. The guard says Not known for
  each one, and names the `.gitattributes` file. The runs do not need a merge.
- The same `export-subst` and `ident` lines for a called reusable workflow and
  for the CI workflow itself. If one of them changes what runs, a new item says
  what the guard does about it.
- An action whose folder is a symbolic link: what runs, and that the guard
  names the link.
- The time that the reads of the called files take in one merge proof.
