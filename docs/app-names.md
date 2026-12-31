# The names of the app

Each name on a screen of the Software Factory app is the real name that GitHub,
Claude or Azure uses, or a noun of the factory. This page is the one list of
those names. A new name goes here first, with its source.

- The first column holds wrong names, one between each pair of quotation marks.
  `tests/js/app-names.test.js` reads that column. A wrong name in the text of
  the page, or in a page that it paints, fails the test.
- The app shows some names from the files of the target, for example the name of
  a work type. The registry holds those names (`.factory/work-types.json`).
- The pages of GitHub, Anthropic and Microsoft were read on 2026-12-31. The keys
  are at the end of this page.

## Names of GitHub, Claude and Azure

| Never write | Write | Whose name | Source |
|---|---|---|---|
| "GitHub's Linux machines", "GitHub Linux runners", "Linux machines" | Standard GitHub-hosted runners, with the runner label, for example `ubuntu-latest` | GitHub | [G1] |
| "Larger runners", "GitHub-hosted larger runners" | Larger GitHub-hosted runners | GitHub | The runner settings page of GitHub, as the owner reads it |
| "Our own runners", "Private runners" | Self-hosted runners | GitHub | [G3] |
| "Copilot coding agent", "Copilot in the cloud" | Copilot cloud agent | GitHub | [G4] [G5] |
| "Copilot on your PC" | GitHub Copilot CLI | GitHub | [G6] |
| "Paid reviews", "Paid review" | Copilot code reviews at Max | GitHub | [G7] [G8] |
| "Claude in the cloud", "Claude tasks" | Claude Code cloud scheduled task, and Claude Code cloud sessions | Claude | [C1] [C2] |
| "Open the session", "Claude session" | Open the cloud session | Claude | [C2] |
| "Claude API dollars" | Claude API: spend limit each month, in US dollars | Claude | [C5] |
| "Azure dollars", "Azure budget" | Azure: cost limit each month, in US dollars. An Azure budget only sends alerts. | Azure | [A1] |
| "Test run", "Tests passed on GitHub" | Workflow run, and CI result passed | GitHub, and the factory for CI result | [G10] |
| "Went into the product" | Merged into main | GitHub | [G11] |

## Nouns of the factory

The source of each is `docs/design.md`.

| Never write | Write | Where |
|---|---|---|
| "Needs you", "Need you" | Your actions (the group), Waits for you (the state) | Jobs |
| "Up next", "Being worked on", "Cannot be read" | Ready, In work, Not known | Jobs |
| "Being built", "Waits for a worker" | Building, and Ready, waits for a builder | Jobs |
| "Not sorted yet" | To sort | Backlog |
| "Add a job" | Add a backlog item | Backlog |
| "Backlog file" | Item file | Show details of a job |
| "Security review" | Security pass (the check), security reviewer (the worker) | Jobs |
| "Sent it back", "Sent back" | The reviewer says FIX FIRST: 2 findings | What happened |
| "Small note", "Small notes" | 2 findings, Low | What happened |
| "Deliberate faults" | Mutation checks | What happened |
| "Files that always get" | Risky paths | Settings |
| "Factory settings" | Settings file, and work-type registry | Settings |
| "Fixed CI runners", "On-demand CI runners" | The kind of the runners and their label, then fixed or on demand | Show details of a job |
| "Version not set" | Version in work: Not set | Releases |
| "Security scan (release)" | Release security scan | Releases |
| "Start again" | Remove the pause | Pause |
| "The factory, by itself" | The factory merges, when the guard allows it | Settings |
| "Live view", "Side panel", "Job panel" | Jobs, and Show details | Each page |

## Not certain

- GitHub changes the name of its cloud agent now. The page about issue
  assignment still says "Copilot cloud agent" [G5], and the factory starts its
  builder from an issue assignment. Look at this name again before a release.
- The registry says "Newest Claude Opus" for the model of a Claude worker
  (SF-MODEL-NEWEST-1). Anthropic writes "Latest models" [C3]. The app shows the
  words of the registry.

## Sources, read on 2026-12-31

- [G1] https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- [G3] https://docs.github.com/en/actions/concepts/runners/self-hosted-runners
- [G4] https://docs.github.com/en/copilot/concepts/agents/cloud-agent/about-cloud-agent
- [G5] https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api
- [G6] https://docs.github.com/en/copilot/concepts/agents/about-copilot-cli
- [G7] https://docs.github.com/en/copilot/concepts/agents/code-review
- [G8] https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-code-review
- [G10] https://docs.github.com/en/actions/get-started/understand-github-actions
- [G11] https://docs.github.com/en/get-started/learning-about-github/github-glossary
- [C1] https://code.claude.com/docs/en/routines
- [C2] https://code.claude.com/docs/en/claude-code-on-the-web
- [C3] https://platform.claude.com/docs/en/models/overview
- [C5] https://platform.claude.com/docs/en/api/overview
- [A1] https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets
