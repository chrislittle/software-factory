# SF-README-CLOUD-BUILDER-1: the README names the Claude cloud builder

**DONE 2026-12-02.** PR: docs/sf-readme-cloud-builder-1. Filed 2026-12-02 from an owner question. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-CLOUD-BUILDER-1** | 2026-12-02. **The README's Supported tools now names the Claude cloud builder, a Claude Code on the web session** |

## What it is

The work-type catalogue has the Claude cloud builder (`anthropic-cloud`, on,
to prove), and design section 9 lists it. The README's Supported tools
picture and its text named only "Claude Code on your PC" as the Claude
builder. So the owner read that Claude Code cannot build in Anthropic's
cloud.

Claude's page says that cloud scheduled tasks are "scheduled and triggered
runs ... each run as a cloud session", and that cloud sessions are available
on the Pro, Max, Ultra and Team plans
(https://code.claude.com/docs/en/claude-code-on-the-web, read 2026-12-02).

## What it must prove

- The README picture (light and dark) and its alt text name the Claude
  cloud builder, marked not built yet.
- The README text says it runs in Anthropic's cloud as a Claude Code on the
  web session, with the source.

## Done (2026-12-02)

- The picture's Claude builder row has two lines: Claude Code on your PC
  (proven) and Claude Code cloud session (not built yet). The start of a
  cloud worker is SF-WORKER-START-CLOUD-1.
- The `desc` of both SVG files and the README alt text say the same, so
  `ReadmeQuickStart.Tests.ps1` holds them to one text.
- One README line names the Claude cloud builder, with the source.
- Found on the way: the Claude reviewer and the Claude security reviewer
  have no cloud work type. Filed as SF-CLOUD-REVIEWERS-1.
