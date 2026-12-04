# SF-FUNCTION-FALLBACK-1: an Azure Functions app is the coordinator if a routine probe fails

**PARKED.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code and infra. Waits for the result of SF-ROUTINE-PROBES-1, and then for the owner's go.

> **Open board** | Assessed and recorded, not wanted yet | 10 | **SF-FUNCTION-FALLBACK-1** | **If routines cannot be the coordinator, nothing else can move jobs yet** |

## What it is

Design section 5, "Where it runs". If any of the six routine probes fails, the
coordinator is an Azure Functions app (Flex Consumption) in its own resource
group: GitHub webhooks for every label, pull request and finished CI run, a
timer, and merging with the GitHub App. The design's estimate is about $2.50 to
$10 a month before storage and Key Vault (Azure retail price list, read
2026-11-28). It needs the owner's go (CLAUDE.md hard rule 7) and scripts
deploy it from a PC the owner chooses.

The step table, the guard and the registry are the same code as with routines;
only the boundary folder and the trigger change.

## What it must prove

- The owner's go, in the conversation, before any Azure resource is made.
- The GitHub App's key stays in Key Vault; code asks Key Vault to sign and
  never reads the key (AGENTS.md section 8).
- A webhook that is not signed by GitHub is refused (test).
- The same sandbox flows as SF-FLOWS-1 pass with the Function as coordinator.
- The deploy scripts have an undo, and a removal that removes (read back).
- The measured cost for one month, written here.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", says that each coordinator
host runs the release that the target's settings file names. It does not
design this for the Azure Functions app. When this item is built, it
decides how one deployment runs one release, and it makes the check of
SF-FACTORY-VERSION-CHECK-1.
