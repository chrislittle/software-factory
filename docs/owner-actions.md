# Owner actions

What only the owner can do. The build session adds a line here instead of
stopping to ask, and moves to other work. Each line says what to do, where,
and what waits for it.

## Open

1. **Choose B or C for the merge call: choice A did not work** (SF-ROUTINE-PROBES-1, probe 3).
   - You chose A on 2026-11-29 and merged the allow rule (`factory-sandbox`
     pull request 29). claude.ai has no documented control for it.
   - What was measured on 2026-11-29: the cloud scheduled task (formerly routine) ran the exact allowed
     command form. The auto mode check still refused it ("Destructive or
     Unwanted Actions"). The request did not reach GitHub (`factory-sandbox`
     pull request 30, run log of the merge probe cloud scheduled task).
   - Not known: why the rule did not apply. The documentation does not say
     whether a cloud scheduled task run reads permission rules from the repository.
   - The build session removes the allow rule again, because it does nothing.
   - Meanwhile the build session builds choice C (SF-MERGE-COMMAND-1). It
     costs nothing and changes no safety setting. Choose B if you want merges
     with no step from you.
   - The text below is the decision as it was first asked.

   **Decide who makes the merge call.**
   - What was measured: GitHub merges a pull request at a named commit, and
     refuses when the head moved. A Claude Code cloud scheduled task could not make that
     call: its auto mode safety check refused it before it reached GitHub.
   - The build session does not change a Claude safety setting.
   - Every choice runs the guard again on the head at merge time, and the
     merge carries the commit id the guard allowed.
   - Choice A (recommended): in the coordinator cloud scheduled task's settings on
     claude.ai, allow the one call `gh api -X PUT repos/<owner>/<repo>/pulls/<n>/merge`
     for the sandbox repositories. Then the build session runs probe 3 again.
   - Choice B: the Azure Functions coordinator makes the merge with the
     factory's GitHub App (about $2.50 to $10 a month, design section 5).
   - Choice C: you run the factory's merge command on your PC for each merge
     (not built yet: SF-MERGE-COMMAND-1).
   - What waits: the factory's own merges in the sandbox. Until you choose, a
     job the guard allows waits at `factory:ci`. Everything else goes on.

3. **Allow the PowerShell Gallery in the cloud scheduled task environment** (SF-CLOUD-BUILDER-1).
   - What was measured: the cloud builder could not install the analyzer, because
     the environment's network refuses `www.powershellgallery.com`.
   - Do this: in claude.ai, the cloud scheduled task environment "Default", network
     settings: allow `www.powershellgallery.com` (and its download host
     `psg-prod-eastus.azureedge.net`, not verified). This changes a network
     security setting, so it is your decision.
   - What waits: nothing; CI runs the analyzer meanwhile. With it, a cloud
     builder runs the full suite before it pushes, as a PC builder does.

4. **Make a Claude API key for the decider's fallback, if you want that path**
   (SF-DECIDER-1).
   - What was measured: the cloud scheduled task decider and the Copilot CLI decider both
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

6. **Choose a licence, and whether the factory's repository goes public**
   (SF-ARCH-REVIEW-1, SF-SHARING-FILES-1).
   - What was found: the repository is private, with no licence, no
     `SECURITY.md` and no `CONTRIBUTING.md`. Nobody else can use the factory
     today.
   - Do this: name a licence, and say public or private. Answer in the build
     session, or in a comment on the factory's pull request for
     SF-SHARING-FILES-1.
   - What waits: SF-SHARING-FILES-1, and sharing the factory with any other
     team.

7. **Decide how `main` gets branch protection** (SF-ARCH-REVIEW-1, finding Q1.2).
   - What was measured: GitHub refused branch protection on the private
     repository with HTTP 403 ("Upgrade to GitHub Pro or make this repository
     public"). GitHub's plans page lists protected branches for private
     repositories under Pro and Team, not Free.
   - So any account with write access can push to `main` or merge outside the
     guard. Today only the factory's own rules stop it.
   - Choice A: make the repository public (action 6). Branch protection then
     costs nothing.
   - Choice B: move to GitHub Pro or Team. This costs money.
   - Choice C: keep it as it is. The guard stays the only gate.
   - Do this: choose A, B or C, and answer in the build session. For A, the
     build session makes the repository public only after action 6. For B,
     change the plan in GitHub's billing settings yourself.
   - The same holds for each target repository.
   - What waits: a merge with no person present on a private repository
     (design section 14.5), and probe 4 of SF-ACTIONS-HOST-1, which needs an
     environment secret. The owner's merge command works meanwhile.

8. **Make a PowerShell Gallery account and an API key** (SF-GALLERY-PUBLISH-1).
   - Why: the one install method is `Install-PSResource SoftwareFactory`
     (design section 14.6).
   - Do this: make the account and the API key yourself. Keep the key on your
     own PC, in your own keeping. Never put it in a repository secret: any
     account with write access can read one, and a leaked key can publish a
     bad module to every owner who installs the factory (design section 14.6).
   - You publish each release from your own PC. The build session never holds
     the key.
   - What waits: SF-GALLERY-PUBLISH-1, then SF-INSTALL-CLEAN-PC-1. Until
     then, the factory runs from a clone of its repository.

9. **Decide the spend for a Windows CI job** (SF-CI-WINDOWS-1).
   - What was found: the factory's CI tests on Linux only. The owner and most
     builders use Windows.
   - The cost: a Windows runner is $0.010 a minute, and a Linux runner
     $0.006 (https://docs.github.com/en/billing/concepts/product-billing/github-actions,
     read 2026-11-29).
   - Do this: say yes or no to one `windows-latest` job that `CI result`
     needs.
   - Answer in the build session.
   - What waits: SF-CI-WINDOWS-1 only.

10. **Read the decisions of the architecture review** (SF-ARCH-REVIEW-1,
    design section 14).
    - The build session made nine decisions on 2026-11-29, by your direction
      to improve the factory the same day.
    - Each one is marked "the owner can reverse it". Say which, if any, you
      reverse. Answer in the build session.
    - Also say whether the PowerShell Gallery's prompt to trust it during the
      install meets your limit of no security warning (design section 14.6).
      SF-INSTALL-CLEAN-PC-1 records whether it shows.
    - What waits: nothing. Each decision stands until you reverse it.

11. **Let the Claude GitHub App read the software-factory repository**
    (SF-COORDINATOR-1).
    - What was measured on 2026-11-29: the build session could not make the
      coordinator cloud scheduled task for `factory-sandbox`. claude.ai answered HTTP 403
      "You don't have access to a repository this scheduled task uses."
      The cloud scheduled task needs two repositories: the target and software-factory,
      whose code it runs. The Claude GitHub App is installed on the sandbox
      repositories only.
    - Do this: on GitHub, open Settings, Applications, the Claude app,
      Configure, and add the software-factory repository. Or make the
      repository public (action 6).
    - What waits: the coordinator's runs in `factory-sandbox` (two events at
      once, a label write from a cloud scheduled task). The GitHub Actions host
      (SF-ACTIONS-HOST-1) does not wait: it puts a pinned copy of the factory
      in the target.

## Done

- 2026-11-29: the owner switched off "Require approval for workflow runs" for
  the Copilot cloud agent (formerly Copilot coding agent) in `factory-sandbox`, and approved the waiting runs
  on pull request 12. `CI result` passed on its head commit. A new Copilot job
  ticket measures that new runs start with no approval.
- 2026-11-29: the owner chose A for the merge call (allow the one call for the
  cloud scheduled task). Open item 1 holds the step that is left.

- 2026-11-29: `factory-sandbox-new` made (private, empty), with the owner's
  approval in the conversation, for the bootstrap's new-project test.
- 2026-11-28: the Claude GitHub App is installed on `factory-sandbox` and
  `factory-sandbox-public`.
- 2026-11-28: the GitHub App for the sandbox is made, with no private key.