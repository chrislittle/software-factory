# Owner actions

What only the owner can do. The build session adds a line here instead of
stopping to ask, and moves to other work. Each line says what to do, where,
and what waits for it.

## Open

1. **Choose B or C for the merge call: choice A did not work** (SF-ROUTINE-PROBES-1, probe 3).
   - You chose A on 2026-11-29 and merged the allow rule (`factory-sandbox`
     pull request 29). claude.ai has no documented control for it.
   - What was measured on 2026-11-29: the routine ran the exact allowed
     command form. The auto mode check still refused it ("Destructive or
     Unwanted Actions"). The request did not reach GitHub (`factory-sandbox`
     pull request 30, run log of the merge probe routine).
   - Not known: why the rule did not apply. The documentation does not say
     whether a routine run reads permission rules from the repository.
   - The build session removes the allow rule again, because it does nothing.
   - Meanwhile the build session builds choice C (SF-MERGE-COMMAND-1). It
     costs nothing and changes no safety setting. Choose B if you want merges
     with no step from you.
   - The text below is the decision as it was first asked.

   **Decide who makes the merge call.**
   - What was measured: GitHub merges a pull request at a named commit, and
     refuses when the head moved. A Claude Code routine could not make that
     call: its auto mode safety check refused it before it reached GitHub.
   - The build session does not change a Claude safety setting.
   - Every choice runs the guard again on the head at merge time, and the
     merge carries the commit id the guard allowed.
   - Choice A (recommended): in the coordinator routine's settings on
     claude.ai, allow the one call `gh api -X PUT repos/<owner>/<repo>/pulls/<n>/merge`
     for the sandbox repositories. Then the build session runs probe 3 again.
   - Choice B: the Azure Functions coordinator makes the merge with the
     factory's GitHub App (about $2.50 to $10 a month, design section 5).
   - Choice C: you run the factory's merge command on your PC for each merge
     (not built yet: SF-MERGE-COMMAND-1).
   - What waits: the factory's own merges in the sandbox. Until you choose, a
     job the guard allows waits at `factory:ci`. Everything else goes on.

3. **Allow the PowerShell Gallery in the routine environment** (SF-CLOUD-BUILDER-1).
   - What was measured: the cloud builder could not install the analyzer, because
     the environment's network refuses `www.powershellgallery.com`.
   - Do this: in claude.ai, the routine environment "Default", network
     settings: allow `www.powershellgallery.com` (and its download host
     `psg-prod-eastus.azureedge.net`, not verified). This changes a network
     security setting, so it is your decision.
   - What waits: nothing; CI runs the analyzer meanwhile. With it, a cloud
     builder runs the full suite before it pushes, as a PC builder does.

4. **Make a Claude API key for the decider's fallback, if you want that path**
   (SF-DECIDER-1).
   - What was measured: the routine decider and the Copilot CLI decider both
     answered five sandbox items correctly on size and version kind.
   - Do this only if you want the Claude API path proven: make a key in the
     Claude Console and store it in the Claude or GitHub secret store yourself.
     The build session never handles a key.
   - What waits: only the Claude API decider probe.

5. **Run the Claude Security branch scan on the guard** (SF-GUARD-1).
   - Why: the branch adds every refusal of the guard, and the rules say you
     run this scan on such a branch. It merged after its review and security
     pass, so the scan reads the merged guard.
   - Do this in your own Claude Code session in the software-factory folder:
     `/claude-security scan my branch at medium` on branch
     `feat/sf-guard-1-the-guard`.
   - The same scan applies to branch `feat/sf-merge-proof-1` (it changes what the guard refuses).
   - What waits: nothing; a finding becomes its own work item.

## Done

- 2026-11-29: the owner switched off "Require approval for workflow runs" for
  the Copilot coding agent in `factory-sandbox`, and approved the waiting runs
  on pull request 12. `CI result` passed on its head commit. A new Copilot job
  ticket measures that new runs start with no approval.
- 2026-11-29: the owner chose A for the merge call (allow the one call for the
  routine). Open item 1 holds the step that is left.

- 2026-11-29: `factory-sandbox-new` made (private, empty), with the owner's
  approval in the conversation, for the bootstrap's new-project test.
- 2026-11-28: the Claude GitHub App is installed on `factory-sandbox` and
  `factory-sandbox-public`.
- 2026-11-28: the GitHub App for the sandbox is made, with no private key.