# SF-COPILOT-AGENT-UNTRUSTED-TEXT-1: the Copilot cloud agent gets its job from the job ticket itself, and the factory gives it no text that says what is data

**OPEN.** Filed 2026-12-24 by SF-WORKER-UNTRUSTED-TEXT-1. Kind: probe and code.

> **Open board** | Open work | 122 | **SF-COPILOT-AGENT-UNTRUSTED-TEXT-1** | **The Copilot cloud agent is assigned to the job ticket, where any account can comment, and no factory text tells it that a comment is data** |

## What it is

The other workers read their job with `Get-SfWorkerJobText`, which prints
only the start record and the trusted records (design section 7, What a
worker reads as its task). The Copilot cloud agent cannot:

- the factory starts it with one REST call that assigns the job ticket to it
  (`Add-SfCopilotAgentAssignee`). The body of the call holds only the
  assignee. So there is no brief, and no text of the factory reaches the
  agent through the call;
- the catalogue entry `copilot-coding-agent` has no agent file;
- the agent runs on GitHub's side. No code gives it the factory module, and
  that it can run a command of the module is not verified.

What GitHub gives the agent from the job ticket (the issue text, the comments
of any account, or only some of them) is not verified: GitHub's
documentation could not be read in the session that filed this item.

The work type is off by default, and it is not in the set of the first run
(design section 14.10). The factory cannot finish a job with it yet
(SF-WORKER-START-GITHUB-1).

Ways to look at:

- the field `custom_instructions` of the `agent_assignment` object of the
  call (GitHub's page, read 2026-11-30, design section 7) with the text of
  `Get-SfWorkerDataText` and the comment id of the start record. The field is
  not measured in the factory's call;
- a limit on who can comment on a public target (SF-STRANGER-RUNS-1).

## What it must prove

- GitHub's documentation page, with the date, or a sandbox measurement: what
  the agent gets from the comments of the job ticket, and from an account
  with no write access.
- A decision in `docs/design.md`, section 7: how the agent gets only trusted
  text, or that the work type stays off on a public target.
- A test of the body of the call, or of the check that keeps the work type
  off, with a mutation check.
- A sandbox run with a harmless comment of a stranger on the job ticket: the
  agent does not act on it.
