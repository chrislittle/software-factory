# SF-TOOL-PARITY-1: each role has a Claude choice and a GitHub Copilot choice in each place

**OPEN.** Filed 2026-12-02 by SF-README-CLOUD-BUILDER-1. Kind: design and work types.

> **Open board** | Stage 1: pieces | 51 | **SF-TOOL-PARITY-1** | **Some roles have a Claude choice but no GitHub Copilot choice, or the other way, so an owner with one tool gets less** |

## What it is

The owner said on 2026-12-02: "its very important we have like for like
solutions for github copilot with claude". The factory is agnostic (design
section 1): an owner with only Claude, or only GitHub Copilot, gets a
working factory.

The work-type catalogue
(`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`) on
2026-12-02, role by role:

| Role | Place | Claude | GitHub Copilot |
|---|---|---|---|
| Coordinator | cloud | Claude Code routines coordinator (to prove) | GitHub Actions workflow coordinator (to prove, off) |
| Builder | PC | Claude Code builder on the PC (proven) | GitHub Copilot CLI builder on the PC (to prove) |
| Builder | cloud | Claude cloud builder (to prove) | GitHub Copilot coding agent (to prove) |
| Reviewer | PC | Claude reviewer (proven) | Copilot CLI reviewer (place to prove, off) |
| Reviewer | cloud | Claude cloud reviewer (to prove, SF-CLOUD-REVIEWERS-1) | Copilot code review at Max (to prove, off) |
| Security reviewer | PC | Claude security reviewer (proven) | Copilot CLI security reviewer (place to prove, off) |
| Security reviewer | cloud | Claude cloud security reviewer (to prove, SF-CLOUD-REVIEWERS-1) | **none** |
| Decider | cloud | Claude Code routine decider, Claude API decider (to prove) | **none**: the Copilot CLI decider has no place yet (to prove, off) |
| Scan | owner session or CI | Claude Security branch and release scans (proven) | the target's code scanning (to prove, off) |

The gaps:
- No sandbox run measured the Claude cloud reviewer or the Claude cloud
  security reviewer (SF-CLOUD-REVIEWERS-1).
- GitHub Copilot has no security reviewer that runs: an owner with only
  GitHub Copilot sees each job on a risky path wait for the owner (README).
- GitHub Copilot has no decider with a place.
- Whether GitHub Copilot code review can be a security reviewer, and
  whether a Claude choice runs on a GitHub-hosted runner, are not verified.

## Claude's new features (added 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1)

Design section 3a (New Claude features and the roles) holds the sources,
all read 2026-12-04, and the decisions. These features fit a role. None
has a catalogue entry yet, and no sandbox run measured one.

| Role | Place | Claude feature | GitHub Copilot match | Items |
|---|---|---|---|---|
| Reviewer | PC | `/code-review` in a `claude -p` run (to prove) | Copilot CLI reviewer (place to prove, off) | SF-REVIEW-COMMANDS-ENTRY-1, SF-REVIEW-COMMANDS-PROBE-1 |
| Reviewer | cloud | Code Review of Claude Ship, which needs a Team or Enterprise plan (to prove) | Copilot code review, started by a setting or a ruleset (to prove, off) | SF-CLAUDE-CODE-REVIEW-ENTRY-1, SF-CLAUDE-CODE-REVIEW-PROBE-1 |
| Reviewer | cloud, started from the PC | Ultrareview, `claude ultrareview`, paid (to prove, off) | Copilot code review at Max, about $10 for each review (to prove, off) | SF-ULTRAREVIEW-ENTRY-1, SF-ULTRAREVIEW-PROBE-1 |
| Reviewer and security reviewer | a GitHub-hosted runner | the Claude Code GitHub Action (to prove) | Copilot code review, which runs as a GitHub Actions job (to prove, off) | SF-CLAUDE-ACTION-REVIEWER-1 |
| Security reviewer | PC | `/security-review` in a `claude -p` run (to prove; the start is not verified) | Copilot CLI security reviewer (place to prove, off) | SF-REVIEW-COMMANDS-ENTRY-1, SF-REVIEW-COMMANDS-PROBE-1 |

What this changes in the gaps above:

- The cloud reviewer gap has two more Claude choices to prove, beside the
  entries of SF-CLOUD-REVIEWERS-1. No feature here fills the cloud security
  reviewer gap.
- Claude's page says that the Claude Code GitHub Action runs on a
  GitHub-hosted runner (https://code.claude.com/docs/en/github-actions,
  read 2026-12-04). No sandbox run measured it.
- `/ship`, `/steward`, PR Steward, auto-fix and Claude Approvals fit no
  role, so they have no row. The GitHub Copilot match of the first four is
  Agent Merge with "Watch and fix", which fits no role too.

## What it must prove

- A design rule in docs/design.md section 9: each role has a Claude choice
  and a GitHub Copilot choice for each place where the factory runs it,
  or the design names the gap and its item.
- A test reads the catalogue and fails when a role has a choice for one
  tool and none for the other, unless the gap is named in the design with
  its item.
- An item for each gap above, each with the sources read and the date.
- The README picture shows every row of the table, with its proof state.
- The app shows the same table, by role and place, with a Claude column and
  a GitHub Copilot column, in the demo too. Today the demo's Work types
  screen lists the Claude cloud builder as "A Claude Code cloud scheduled
  task or Claude Managed Agents", and the owner did not recognise it as
  Claude Code on the web. The app names it with Claude's own name, Claude
  Code on the web, beside the GitHub Copilot cloud agent.
- `tools/Update-SfAppDemo.ps1` is run after the demo data changes.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 7 now names two paths for builders, the Claude path and the
GitHub Copilot path, each with a builder on the PC and a builder in the
cloud. The rules that choose between them are SF-ROUTE-PATHS-1. They run
only when a target has a usable builder of each path, so each gap of this
item's table decides whether a target has both paths.

## Added 2026-12-14 (SF-BUILDER-HOST-1)

The builder host is now a choice for each target: a GitHub-hosted runner,
a builder-only runner pool of the owner (never a CI runner), or Anthropic's cloud, and never the PC
by default (design section 7, Where builders run by default). Both paths
run at the same time, each within its own plan's limit. The parity table
needs a row for each host:

- Claude: the Claude Code GitHub Action builder on a runner
  (SF-ACTION-BUILDER-1), and the Claude cloud builder in Anthropic's cloud
  (SF-CLOUD-BUILDER-1).
- GitHub Copilot: the Copilot cloud agent. On a private target it runs on
  the owner's builder-only pool of ephemeral single-use self-hosted runners.
  Two factory jobs ran there on 2026-12-14 with no billable minutes; that no
  sign-in is left is not checked (SF-COPILOT-RUNNER-PROBE-1).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 11 (should fix): the catalogue says things that are not true. `routine-decider` and `claude-api-decider` are on (catalogue lines 354-391), but design lines 1997-2003 say such an answer counts for nothing; the two Claude reviewers say proven (catalogue lines 168, 194) and no run is recorded; a Copilot-only owner is told to make a Claude Code Desktop task (`PcWorkerStart.ps1:498`).
