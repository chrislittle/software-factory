# SF-CLOUD-ENVIRONMENT-NEEDS-1: a target says which sites its cloud workers need, and the factory checks the cloud environment for them

**OPEN.** Filed 2026-12-30 from an owner question during the sandbox setup. Kind: design, schema and code.

> **Open board** | Stage 1: pieces | 53 | **SF-CLOUD-ENVIRONMENT-NEEDS-1** | **A project that needs a site such as the PowerShell Gallery finds out only when its cloud builder fails** |

## What is wrong

A Claude cloud worker runs in a cloud environment of the owner. The network
settings of that environment say which sites the worker can reach. Different
projects need different sites.

The factory does not know what a target needs. The settings file has no
field for it, the install does not ask, and the readiness check says nothing.
The builder finds the refusal in its run. SF-CLOUD-BUILDER-1 measured this
with the PowerShell Gallery. SF-CLOUD-TEST-TOOLS-1 went around it for two
test tools only, with pinned files in the prompt of the builder.

## What the documentation says

Source: https://code.claude.com/docs/en/cloud-environments and
https://code.claude.com/docs/en/routines, read 2026-12-30.

- An environment has one of three network levels: None, Limited or Full.
- Limited has a default list of sites while "Allow package managers" is on.
  The list has the npm, PyPI and NuGet registries. It does not have
  `www.powershellgallery.com`.
- The owner can add sites under "Allowed domains", one on each line.
- An environment can have a setup script that installs tools before the
  session starts.
- The pages describe no file of a repository that sets an environment, and no
  programming interface that reads or changes one. The owner sets it on the
  web.
- Each cloud scheduled task names its environment.

## A proposal, for the design

- The settings file of the target lists the sites and the tools that its
  builder needs, with the reason for each. It also names the cloud
  environment. It never holds a secret.
- The install reads the project and proposes the list. The owner confirms it.
- The factory gives the owner the exact lines to paste into "Allowed
  domains", because only the owner can change the environment.
- The factory does not ask for the level Full. It asks for each site by name.
- A short check in the cloud environment tries each site, and the readiness
  check shows the result. With no check, the line says Not known.
- The list is one list for each builder place, because a runner on GitHub and
  the Copilot cloud agent have network rules of their own (not verified here).

## What it must prove

- The design first, then the schema change with its version, sample and test.
- In the sandbox, a target that lists a site which its environment refuses
  gets a readiness line that names the site and the fix, before a builder
  starts.
- After the owner adds the site, the same line says Passed, and a builder
  uses the site.
- A target with no list works as today.
