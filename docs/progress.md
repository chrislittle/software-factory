# Progress log

What the build session did, newest first. The owner reads this in the
morning. Each line: the item, and what happened. Each heading is a date in UTC.

## 2026-11-29

- SF-ROUTINE-PROBES-1, probes 4 and 5: two events at once acted once with a
  lock made of claim comments (a git reference lock is refused by the cloud
  proxy); an hourly run found work no event had reached. SF-COORDINATOR-1
  filed: the coordinator routine and its lock.
- SF-WORDS-1 merged (pull request 4). SF-SETTINGS-1 and SF-REGISTRY-1
  started.
- SF-ROUTINE-PROBES-1, probes 1 to 3 run in `factory-sandbox`:
  - A label and a pull request event each woke a routine in 7 to 12 seconds.
  - A label that a CI job adds woke it too, so "CI finished" can wake the
    coordinator.
  - GitHub merges at a named commit and refuses when the head moved.
  - A routine could not make the merge call: Claude's auto mode safety check
    refused it. Your decision is in docs/owner-actions.md.
  - A new routine got all of the account's connectors (mail, files) unless it
    asked for none. Every factory routine now asks for none.
- SF-GUARD-1 and SF-STEP-TABLE-1 started in parallel.
- SF-MODULE-1 merged (pull request 2): the module skeleton and the schema
  checker. Four reviews found 9 defects in the loader and the checker, all
  fixed with tests. 26 mutation checks: 25 caught, 1 with no effect.
- SF-SANDBOX-1 merged in `factory-sandbox` (its pull request 2): a practice
  module, a CI that ends in `CI result` (proven to fail when a test fails),
  and 21 work items. It is an ordinary project, so the bootstrap can be
  tested on it.
- SF-WORDS-1 in review: the factory names no target and no target's product,
  and the design says it works on any project with any tools and puts itself
  into a repository (the bootstrap). This followed your question about a word from
  another project in the rules.
- `factory-sandbox-new` made: an empty private repository for the bootstrap's
  new-project test.
- SF-SCAFFOLD-1 merged (pull request 1). The independent review found 3
  defects in the gates; all fixed with tests. 31 mutation checks, 31 caught.

## Next

- SF-WORDS-1 merges, then SF-SETTINGS-1 and SF-REGISTRY-1 start.
- SF-GUARD-1 and SF-STEP-TABLE-1 are reviewed and merged.
- Routine probe 6 (one version of 15 items inside the run limits) on the
  first batch.