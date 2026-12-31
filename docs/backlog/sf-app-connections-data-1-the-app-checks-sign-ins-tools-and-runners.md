# SF-APP-CONNECTIONS-DATA-1: the app checks the sign-ins, the tokens, the local tools and the CI runner machines

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 44 | **SF-APP-CONNECTIONS-DATA-1** | **Settings does not show the sign-ins, the tokens, the local tools or the CI runner machines** |

## What it is

The approved mock-up's Connections screen shows each sign-in and token the
factory needs (gh, Claude Code, Copilot CLI, the Claude API key), when each
expires, and the local tools with their versions. Its Compute screen shows
the state of each CI runner machine. The app checks only its own reads of
GitHub, so SF-APP-MOCKUP-1 shows those parts as "Not known yet".

`Test-SfFactoryReady` (design section 14.6) already says, for each thing
the factory needs, passed, missing or Not known. `Start-SfApp` can give its
answer to the page. A token's value never reaches the page: only its state
and its expiry.

## What it must prove

- `Start-SfApp` gives the readiness answer under `/api/`, with a schema.
- node tests drive the two screens with a sample of that answer; a check
  that could not run is Not known, never connected.
- No token or secret is in the answer, and a test holds that.

## Added 2026-12-31 (SF-APP-DESIGN-A-1)

Compute is now Settings, CI runners. It and Settings, Connections no longer show
the parts that could only say "Not known yet". This item adds them with their
data.
