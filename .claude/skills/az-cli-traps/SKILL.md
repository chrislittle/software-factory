---
name: az-cli-traps
description: Azure CLI, GitHub CLI and shell traps that gave wrong results in an earlier project with no error - Git Bash path mangling, `[?...]` and `&` eaten by cmd through az.cmd, commands with no `--ids`, Azure Policy `modify` that reports success, and GitHub tokens refused by SAML organizations. Use when you write or review an `az` or `gh` call, an Azure or GitHub probe, or the Azure Functions fallback's deploy scripts, or run az yourself.
---

# Azure CLI and GitHub CLI traps

Every `az` and `gh` call in the product lives in the boundary folder
(CLAUDE.md hard rule 2). A probe or a deployment in Azure needs the owner's
go-ahead (hard rule 7).

## Measured in an earlier project

- **Read `az <command> --help` (or `gh <command> --help`) before you write the
  call, every time.** Three defects in two days came from a command that was
  reasonable and wrong: a retired one, one whose output had no field the
  script read, and one with no `--ids`. Each took ten seconds to check.
- **Git Bash mangles `/subscriptions/...` arguments.** Use
  `MSYS_NO_PATHCONV=1`, or PowerShell, for az.
- **PowerShell through the `az` CMD shim eats `[` and `?`.** A JMESPath filter
  `--query "[?...]"` never reaches Azure; what comes back is an error string,
  which a script then treats as a resource name. In PowerShell use
  `az ... -o json | ConvertFrom-Json | Where-Object {...}`. Plain `--query`
  projections without brackets are fine.
- **Never put `&` in a URL passed to `az rest`.** cmd treats `&` as a command
  separator: a filtered lookup came back as EVERY object, with exit code 1. One
  query parameter per call, and filter the rest in PowerShell.
- **`--ids` is not universal** (`az acr delete --ids` fails and asks for a
  name). Where a resource must be addressed by id, use the generic
  `az resource delete --ids` and `az resource show --ids`.
- **An Azure Policy with the `modify` effect puts your setting back and reports
  success.** `az ... update` exits 0 and the property still reads the old
  value. Never take an exit code as proof for a property a policy may govern:
  READ IT BACK.
- `az rest --body @file` from Git Bash gave "Dataset invalid" for a body that
  works from pwsh: use pwsh for those calls.
- **An organization with SAML single sign-on refuses a token that is not
  authorized for it: GitHub answers 403, even on the organization's public
  repositories** (measured in an earlier project). A token is authorized for
  one organization by its owner, so never ask the owner to authorize a token
  for an organization that is not his. Read public release facts with no
  token and a generic User-Agent, and pin an action by its full commit SHA.
- **Before you build on an Azure capability, run the cheapest real probe** (a
  validate of a one-resource template, or one resource created and deleted at
  once), on the owner's go. A quota or a validate can say yes when the create
  says no.

## For the factory

- **Check `$LASTEXITCODE` after every `gh` and `az` call.** A failed native
  command does not throw in PowerShell.
- **Ask `gh` for JSON** (`--json <fields>`) and parse it; never parse the
  table output. A field you did not ask for is not there.
- **A GitHub list has pages.** `gh api --paginate`, or follow the `next` link;
  one page read as the whole set is a defect (review-traps).
- **Design section 5:** the cloud proxy of Claude Code cloud scheduled tasks (formerly routines) refuses
  `gh pr` and `gh issue` (documentation read 2026-11-28). Whether a merge
  through the REST interface works from a cloud scheduled task is not verified; the probe
  SF-ROUTINE-PROBES-1 decides it.
