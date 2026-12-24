# SF-COPILOT-FACTS-1: three facts about GitHub Copilot need a page of GitHub's documentation

**OPEN.** Filed 2026-12-24 by SF-GATES-2. Kind: documents, and code if a fact is wrong.

> **Open board** | Open work | 145 | **SF-COPILOT-FACTS-1** | **Three facts about how GitHub Copilot reads the rules have no source** |

## What it is

`tools/Update-SfCopilotInstructions.ps1` writes two files for GitHub Copilot.
Three facts behind them are not verified:

- Copilot reads the skills in `.claude/skills`.
- Copilot code review reads a skill folder named `code-review`.
- Copilot follows no link in its instructions.

SF-GATES-2 tried one page of docs.github.com on 2026-12-24 from a cloud
session. The network settings of that session refuse docs.github.com, so
nobody read a page. The tool's help now says "not verified" for each fact.

`.github/copilot-instructions.md` needs none of the three to be true: each
rule that every task needs is written out in it.
`.github/skills/code-review/SKILL.md` needs the second one. If it is false,
that copy has no reader, and Copilot code review does not get the review rules
from it.

## What to do

- Open the pages of docs.github.com in a session that can reach them, or allow
  docs.github.com in the network settings of the cloud environment. That
  setting is the owner's.
- Write the page and the date read beside each fact in the tool's help.
- If a page says that a fact is wrong, change what the tool writes.
- If no page answers, measure the fact in `factory-sandbox`, or keep "not
  verified".

## What it must prove

- Each of the three facts in the tool's help has a page and a date, or a
  sandbox measurement, or the words "not verified" with the reason.
- `tests/unit/CopilotInstructions.Tests.ps1` passes after the change.
