# SF-SANDBOX-REGISTRY-V2-1: old registries still mark the Azure Functions coordinator to-prove

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1 (review round 1). Kind: code and sandbox.

> **Open board** | Open work | 49 | **SF-SANDBOX-REGISTRY-V2-1** | **A registry written before the not-built value can still accept the Azure Functions coordinator** |

## What is wrong

`work-types` v2 marks the Azure Functions app coordinator `not-built`, but
only in the catalogue and in registries the bootstrap writes from now on.
The reader still reads a version 1 registry as it is. In a version 1
registry, that entry is `to-prove`, so an owner who set it on and accepted
it there (`ownerAcceptsUnproven`) still has a coordinator with no code that
the role check and routing count as usable. The bootstrap never rewrites a
target's registry. The registries in `factory-sandbox` and
`factory-sandbox-new` are version 1.

## What it must prove

- A rule that a registry entry whose key the catalogue marks `not-built` is
  never usable, whatever the target's registry says; a test with a version 1
  registry that accepts the Azure Functions coordinator, and its mutation.
- Or: the bootstrap moves a version 1 registry to version 2 in its pull
  request, with the catalogue's `proof`, `needs` and `agentFile`, keeping the
  owner's `on` and limits; a test and a sandbox run on `factory-sandbox-new`.
