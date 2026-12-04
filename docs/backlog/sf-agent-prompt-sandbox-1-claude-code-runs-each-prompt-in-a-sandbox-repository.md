# SF-AGENT-PROMPT-SANDBOX-1: Claude Code runs each prompt of the README in a sandbox repository

**OPEN.** Filed 2026-12-04 by SF-AGENT-INSTALL-1. Kind: probe. The owner starts each run.

> **Open board** | Open work | 5 | **SF-AGENT-PROMPT-SANDBOX-1** | **No agent has run the install, update or health check prompt yet: only a test of the words holds them** |

## What it is

SF-AGENT-INSTALL-1 wrote four prompts in the README and the user guide, and
one agent guide, `docs/agent-guide.md` (design section 16). A test holds
each prompt to the tools: each tool and each parameter that a prompt names
exists. A test cannot show that an agent that gets only the prompt does the
task, shows the plan first, and asks the owner what it must ask. A build
session does not run an agent against GitHub.

## What it must prove

Each run uses Claude Code on the owner's PC. The agent gets only the prompt
from the README, with the placeholders replaced. It gets no other help.

- **Install into a new repository.** The target is a sandbox repository
  with one commit and no factory file: a new one, or `factory-sandbox-new`
  after the factory is out of it. The agent shows the plan of the install
  tool before it changes anything. After the owner's yes, it makes the
  labels, the control issue and one pull request.
- **Install into an existing repository.** The target is a sandbox
  repository with its own CI workflow and files. The same proof, and the
  agent says what the install adds to the CI.
- **Run a health check.** The target is `factory-sandbox-new` with the
  factory in it. The agent changes nothing.
- **Update to the newest release.** The target is `factory-sandbox-new`
  with the GitHub Actions coordinator and an older module copy. The agent
  says that the factory has no releases, shows the plan, and after the
  owner's yes opens the pull request that updates the copy.
- Each run ends with `Test-SfFactoryReady`. The agent gives each line as
  Passed, Missing or Not known, and a list of what is left. It guesses
  nothing: a line that is Not known stays Not known.
- In each run, the record says each question that the agent asked, and each
  step that it gave to the owner. The agent did none of these: a change to
  a setting on GitHub, a GitHub App, a secret, a scheduled task in the
  Claude app, the merge of the pull request.
- The agent read no private key and no secret value, and it ran no command
  that is not a tool of the factory, `gh` for a read, or `git` in the
  factory folder.
- Each step that did not go as the guide says becomes a fix to the guide or
  the prompt, or its own item. The result goes into the Done section.
