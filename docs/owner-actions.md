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
   - Choice C is built (SF-MERGE-COMMAND-1, done 2026-11-29). It costs
     nothing and changes no safety setting. Choose B if you want merges with
     no step from you.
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
     (built: SF-MERGE-COMMAND-1, `./tools/Merge-SfJob.ps1`).
   - What waits: the factory's own merges in the sandbox. Until you choose, a
     job the guard allows waits at `factory:ci`. Everything else goes on.

3. **Allow the PowerShell Gallery in the cloud environment** (SF-CLOUD-BUILDER-1).
   - What was measured: the cloud builder could not install the analyzer, because
     the environment's network refuses `www.powershellgallery.com`.
   - Do this: in claude.ai, the cloud environment "Default", network
     settings: allow `www.powershellgallery.com` (and its download host
     `psg-prod-eastus.azureedge.net`, not verified). This changes a network
     security setting, so it is your decision.
   - What waits: nothing; CI runs the analyzer meanwhile. With it, a cloud
     builder runs the full suite before it pushes. If a test still fails,
     the builder pushes, and CI sends the job back to a builder.
   - On hold (2026-12-04): you chose to try first a route that changes no
     network setting (SF-CLOUD-TEST-TOOLS-1). The cloud worker prompt gets
     Pester and PSScriptAnalyzer from two pinned files, and the builder runs
     the tests before it pushes. If a live cloud run
     proves it, this action is not needed.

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
     `/claude-security scan branch feat/sf-guard-1-the-guard at medium`.
   - The same scan applies to branch `feat/sf-merge-proof-1` (it changes what the guard refuses):
     `/claude-security scan branch feat/sf-merge-proof-1 at medium`.
   - Branch `feat/sf-verdict-source-1` (it adds a refusal of the guard):
     `/claude-security scan branch feat/sf-verdict-source-1 at medium`.
     **Done 2026-11-30:** the owner ran it. It found 0 vulnerabilities.
   - Branch `feat/sf-fail-before-pass-after-1` (it adds the test record
     refusal of the guard, SF-FAIL-BEFORE-PASS-AFTER-1):
     `/claude-security scan branch feat/sf-fail-before-pass-after-1 at medium`.
     **Done 2026-12-04:** the owner ran it on the merge commit of pull
     request 81. It found 0 vulnerabilities.
   - Branch `feat/sf-gaming-review-1` (it adds the gaming refusal of the
     guard, SF-GAMING-REVIEW-1):
     `/claude-security scan branch feat/sf-gaming-review-1 at medium`.
     **Done 2026-12-04:** the owner ran it on the merge commit of pull
     request 85 (50 changed files). It found 0 vulnerabilities.
   - What waits: nothing; a finding becomes its own work item.

7. **Decide which sandbox stays after version 1, and whether it is public**
   (SF-ACTIONS-HOST-1).
   - The three sandbox repositories are private, and their CI uses your
     GitHub Actions minutes. About 90 percent of the month's minutes were used
     on 2026-11-29.
   - All three histories are clean: no real email address, no secret, and no
     word of another project (checked 2026-11-29).
   - Do this: name the one sandbox to keep, and say public or private. The
     others are archived after version 1.
   - What waits: probe 4 of SF-ACTIONS-HOST-1 (a merge with no person present
     needs an environment secret, which a private repository on GitHub Free
     cannot have), and branch protection in the sandbox.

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

11. **Choose the reviewer's identity, and make its GitHub App** (SF-VERDICT-SOURCE-1,
    design section 5, One identity for each role).
    - What was found: the builders, the reviewer, the security reviewer and
      the coordinator all post as your GitHub user. So the guard cannot prove
      that the reviewer wrote a SHIP. A builder can write the same words.
    - What is built: if the factory merges by itself, the guard refuses a
      verdict from your user. While you press merge, nothing changes.
    - The bootstrap still writes your user as the reviewer and the security
      reviewer. Your actions of the bootstrap says that builders use that
      account too. Do choice A before you let the factory merge by itself.
    - Choice A (recommended if you use Claude): one GitHub App for the
      reviewer and the security reviewer. Do the steps below. Then the build
      session puts the App in both trusted sources: `reviewer` and
      `securityReviewer`.
    - Choice B (if you use only GitHub Copilot): Copilot code review. You make
      nothing now. The review bake-off proves it first.
    - Choice C: you press merge for every job. The factory never merges by
      itself, and you make nothing.
    - Choice A needs a public target, or GitHub Pro or Team for a private
      target. GitHub Free allows environments only in public repositories
      (GitHub documentation, read 2026-11-29).
    - The build session never handles the key of the App. Only you hold it.

    Steps for choice A. Make the App (GitHub, Registering a GitHub App, read
    2026-11-29):

    1. On GitHub, click your profile picture. Then click **Settings**.
    2. In the left sidebar, click **Developer settings**. Then click **GitHub Apps**.
    3. Click **New GitHub App**.
    4. In **GitHub App name**, type a name. GitHub says: "The name cannot be
       longer than 34 characters." For example, type `<your-login>-factory-reviewer`.
       Write the name down.
    5. In **Homepage URL**, type the URL of the target repository.
    6. Clear **Active**. Then the App gets no webhook events.
    7. Under **Permissions**, set **Issues** to **Read and write**.
    8. Set **Pull requests** to **Read-only**. The reviewer writes its verdict as
       an issue comment, not as a pull request review.
    9. Set **Contents** to **Read-only**. Keep every other permission at **No access**.
    10. Under **Where can this GitHub App be installed?**, select **Only on this account**.
    11. Click **Create GitHub App**.
    12. If the page of the new App shows an **App ID**, write it down. (The
        page read does not say where GitHub shows it: not verified.)

    Make the key (GitHub, Managing private keys for GitHub Apps, read 2026-11-29):

    13. Go back to **Developer settings**, then **GitHub Apps**. Next to the
        new App, click **Edit**.
    14. In the left sidebar, click **Credentials**. Then click **Key pairs**.
        Click **New key**. Your PC gets a PEM file. GitHub stores only the
        public part of the key.
    15. Keep the PEM file on your PC only. Do not send it to a build session.
        Do not put it in a repository.

    Install the App on the target (GitHub, Installing your own GitHub App,
    read 2026-11-29):

    16. On the **Edit** page of the App, click **Install App**.
    17. Click **Install** next to your account.
    18. Select **Only select repositories**. Then select the target repository.
    19. Click **Install**.

    Put the key where only the reviewer can read it (GitHub, Managing
    environments for deployment, read 2026-11-29):

    20. In the target repository, click **Settings**.
    21. In the left sidebar, click **Environments**. Then click **New environment**.
    22. Type `factory-reviewer`. Then click **Configure environment**.
    23. In **Deployment branches**, select **Selected branches and tags**.
    24. Click **Add deployment branch or tag rule**. In **Ref type**, click **Branch**.
    25. Type the name of the default branch, for example `main`. Click **Add rule**.
    26. Under **Environment secrets**, click **Add secret**.
    27. In the name, type `FACTORY_REVIEWER_KEY`. In the value, paste all the
        text of the PEM file. Click **Add secret**.
    28. Delete the PEM file from your PC. If you need a key again, make a new key.
    29. In the build session, give the App name, and the App ID if you have it.
        Do not give the key. The build session writes the App as the
        `reviewer` source and as the `securityReviewer` source.

    - Not verified: that the branch rule keeps the secret from a workflow on a
      job branch. SF-REVIEWER-APP-1 measures it in the sandbox first.
    - What waits: SF-REVIEWER-APP-1 (the reviewer posts with the App), and
      every merge that the factory makes by itself.

12. **Run the four prompts for an AI agent in a sandbox repository** (SF-AGENT-PROMPT-SANDBOX-1,
    SF-AGENT-PROMPT-SANDBOX-COPILOT-1).
    - The README has four prompts: two for an install, one for a health
      check and one for an update. No agent ran one of them yet.
    - What to do: copy each prompt into Claude Code on your PC, with a
      sandbox repository as the target. Do the same with GitHub Copilot.
    - Each item file says which sandbox repository each run needs.
    - What waits: the proof that an agent with only the prompt does the
      task, shows the plan first, and asks you what it must ask.

14. **Make the merge GitHub App, and let only that App change main, in a sandbox first**
    (SF-MERGE-IDENTITY-BYPASS-1, design section 5, The merge identity).
    - What was found: GitHub knows nothing of the guard. Every worker writes
      with your account, and your account can merge. So a worker can merge
      its own pull request past the guard.
    - The plan: one GitHub App of yours is the only account that can change
      main. Only one job on main holds its key, and that job runs the guard
      first.
    - **Do not start this action yet. It waits for SF-WORKER-ADMIN-TOKEN-1.**
      Today a worker on your PC uses your account, which is an admin of the
      repository. Such a worker can change the setting that guards the key,
      read the key, and put the setting back. Then the App protects nothing.
      SF-WORKER-ADMIN-TOKEN-1 makes the workers use an account with no admin
      rights. The build session tells you when it is done. Then the line
      Worker admin rights of `Test-SfFactoryReady` says Passed.
    - Since 2026-12-14, the aim is that no worker of any role runs on your
      PC by default. A worker then runs on a GitHub-hosted runner, on a
      pool of your own runners that only build and never run CI, or in
      Anthropic's cloud (design rule 2; design section 7, Where builders run
      by default).
    - The wait above applies while any work type on your PC is on, of any
      role. Since 2026-12-16 a new install sets no work type on your PC
      (SF-WORKTYPE-STARTER-SET-1). A target that an older install made can
      still have the Claude reviewers on your PC. Then the wait applies.
    - When no work type on your PC is on, this action waits for the proof
      of each builder of the target:
      - a Claude builder: SF-ACTION-BUILDER-SANDBOX-1 shows whether it can
        change a rule or read a secret. For the Claude cloud builder in
        Anthropic's cloud, this passed on 2026-12-15 (probe 6). For a
        Claude builder on a runner, probes 1 to 5 are still to run;
      - the Copilot cloud agent: SF-COPILOT-RUNNER-PROBE-1 and
        SF-COPILOT-AGENT-1 show the same. Its pull requests and commits
        carry your GitHub user.
    - If a worker had admin rights at any time while the key existed, make a
      new key and delete the old one (step 19, and **Delete** next to the old
      key on the same page).
    - Do these steps in a sandbox repository first. The repository must be
      public, or your account must have GitHub Pro (action 7). GitHub Free
      has no environment secrets in a private repository.
    - Do not make the ruleset of part D on a real target yet. Part D on a
      real target waits for the sandbox probes of SF-MERGE-WORKFLOW-1. The
      merge workflow `.github/workflows/factory-merge.yml` is built, and the
      bootstrap adds it with the GitHub Actions coordinator. After part D,
      make these changes in `.factory/settings.json`, in this order, in one
      pull request:
      1. Make sure that the reviewer and the security reviewer in
         `trustedSources` post from GitHub Apps that no builder uses.
      2. Set `factoryMergesByItself` to `true`.
      3. Set `mergeCall` to `merge-workflow`, with `schemaVersion` 10.
      The merge workflow merges with no press of yours. With
      `factoryMergesByItself` false, the factory refuses the settings file.
      Then the merge command asks the merge workflow, and GitHub refuses no
      merge of the factory.
    - The build session never handles the key. You hold it only until step 27.
      After that, only the environment holds it, when no worker has admin
      rights.

    Part A. Make the App (GitHub, Registering a GitHub App, read 2026-11-29):

    1. On GitHub, click your profile picture. Then click **Settings**.
    2. In the left sidebar, click **Developer settings**. Then click **GitHub Apps**.
    3. Click **New GitHub App**.
    4. In **GitHub App name**, type `<your-login>-factory-merge`. GitHub says:
       "The name cannot be longer than 34 characters."
    5. In **Homepage URL**, type the URL of the sandbox repository.
    6. Clear **Active** under **Webhook**. Then the App gets no webhook events.
    7. Under **Repository permissions**, set **Contents** to **Read and write**.
       The merge call needs it.
    8. Set **Pull requests** to **Read and write**.
    9. Set **Issues** to **Read and write**. The merge command changes the
       labels and the status comment of the job.
    10. Set **Checks** to **Read-only**, and **Actions** to **Read-only**. The
        guard reads the CI result.
    11. Keep every other permission at **No access**. Do not give
        **Administration**.
    12. Under **Where can this GitHub App be installed?**, select **Only on this account**.
    13. Click **Create GitHub App**.
    14. Write down the **App ID** of the new App. You type it in step 26.

    Part B. Install the App (GitHub, Installing your own GitHub App, read
    2026-11-29):

    15. On the **Edit** page of the App, click **Install App**.
    16. Click **Install** next to your account.
    17. Select **Only select repositories**. Then select the sandbox repository.
    18. Click **Install**.

    Part C. Put the key where only the merge job can read it (GitHub,
    Managing private keys for GitHub Apps, and Deployments and environments,
    both read 2026-12-05):

    19. On the **Edit** page of the App, in the left sidebar, click
        **Credentials**. Then click **Key pairs**. Click **New key**. Your PC
        gets a PEM file.
    20. In the sandbox repository, click **Settings**. In the left sidebar,
        click **Environments**. Then click **New environment**.
    21. Type `factory-merge`. Then click **Configure environment**.
    22. In **Deployment branches and tags**, select **Selected branches and tags**.
    23. Click **Add deployment branch or tag rule**. In **Ref type**, keep **Branch**.
        Do not select **Tag**. Type `main`. Click **Add rule**.
    24. Clear **Allow administrators to bypass configured protection rules**.
        Click **Save protection rules**.
        GitHub says: "Allowing administrators to bypass protection rules is
        only available for public repositories" on GitHub Free, Pro and Team.
    25. Under **Environment secrets**, click **Add environment secret**. In
        the name, type `FACTORY_MERGE_KEY`. In the value, paste all the text
        of the PEM file. Click **Add secret**.
    26. Under **Environment variables**, click **Add environment variable**.
        In the name, type `FACTORY_MERGE_APP_ID`. In the value, type the App ID
        of step 14. Click **Add variable**.
    27. Delete the PEM file from your PC. If you need a key again, make a new key.

    After Part C, run the readiness check. When the merge workflow is on
    main, the line **Merge environment** must say Passed. If it says
    Missing, do what the line says.

    Part D. Let only the App change main (GitHub, Creating rulesets for a
    repository, read 2026-12-05). Make two rulesets:

    28. In the sandbox repository, click **Settings**. In the left sidebar,
        click **Rulesets**. Click **New ruleset**, then **New branch ruleset**.
    29. In **Ruleset name**, type `main rules`. Set the enforcement status to **Active**.
    30. Leave the **Bypass list** empty.
    31. Click **Add a target**. Select the default branch.
    32. Select **Restrict deletions**, **Require a pull request before
        merging** and **Block force pushes**. Keep the required approvals at 0.
    33. Select **Require status checks before merging**. Add the check `CI result`.
    34. Click **Create**.
    35. Click **New ruleset** again, then **New branch ruleset**. In **Ruleset
        name**, type `merge identity`. Set the enforcement status to **Active**.
    36. In **Bypass list**, click **Add bypass**. Find the App of step 4.
        Select it. Click **Add Selected**.
    37. Next to **Always allow**, click the menu. Click **For pull requests only**.
    38. Click **Add a target**. Select the default branch.
    39. Under the rules, select **Restrict updates** only. Click **Create**.
    40. In the build session, give the App name and the App ID. Do not give the key.

    - Then the build session runs the readiness check, and the sandbox
      probe of SF-MERGE-IDENTITY-BYPASS-1: a merge with your account is
      refused, and a merge with the App after the guard works.
    - Not verified: that GitHub refuses a merge by your account after part D,
      and that the branch rule of step 23 keeps the key from a run on a job
      branch or on a tag named `main`. The probe measures both.
    - What waits: SF-MERGE-IDENTITY-BYPASS-1 (the probe), SF-MERGE-WORKFLOW-1,
      and every merge that the factory makes by itself.

15. **Only while a worker runs on your PC: sign `gh` on your PC in with a token that has no admin rights**
    (SF-WORKER-ADMIN-TOKEN-1, design section 5, The worker's token on the PC).
    - **Do this action only while a work type on your PC is on, of any
      role.** On 2026-12-14 you set the aim that no worker runs on your PC
      by default, and that your PC runs only the control panel. Since
      2026-12-16 a new install sets no work type on your PC
      (SF-WORKTYPE-STARTER-SET-1). If you set one on, or an older install
      set one on, this action applies.
    - Why the step for every owner was withdrawn: the sign-in of `gh` is for
      the whole PC. A switch changes every other project on your PC. You
      must never have to change your own sign-ins.
    - Before 2026-12-14, this action was a step before action 14 for every
      owner (decided 2026-12-11).
    - If you choose a work type on your PC, the bootstrap warns you first:
      a PC worker runs with your own GitHub sign-in and rights. Then do the
      steps below. The warning is not built yet (SF-BOOTSTRAP-PLAN-KEY-1).
    - Today the line Worker admin rights of `Test-SfFactoryReady` still
      checks every target, and it still names this action. A change makes
      it check only a target with a work type on your PC
      (SF-WORKER-ADMIN-PC-ONLY-1).
    - What was found: `gh` on your PC uses your full account. Every worker on
      the PC can use it, so every worker is an admin of the repository.
    - The plan: a fine-grained personal access token that can push, comment,
      label and open pull requests, but cannot change settings, rules or
      secrets. You make admin changes in the browser.
    - The build session never sees the token. You copy it, and one command
      gives it to `gh` from the clipboard.
    - After the sign-in, the build session runs the sandbox probe. If a part
      of the factory fails with the token, sign in again with
      `gh auth login --web`, and the build session tells you.

    Part A. Make the token (GitHub, Managing your personal access tokens,
    read 2026-12-11):

    1. On GitHub, click your profile picture. Then click **Settings**.
    2. In the left sidebar, click **Developer settings**. Then click
       **Personal access tokens**, then **Fine-grained tokens**.
    3. Click **Generate new token**.
    4. In **Token name**, type `factory PC worker`.
    5. In **Expiration**, select 90 days.
    6. In **Resource owner**, keep your account.
    7. Under **Repository access**, select **Only select repositories**.
       Select the factory repository and the two sandbox repositories.
    8. Under **Permissions**, add these repository permissions, each with the
       access shown: **Contents**: Read and write; **Pull requests**: Read
       and write; **Issues**: Read and write; **Actions**: Read and write;
       **Workflows**: Read and write; **Commit statuses**: Read-only.
       **Metadata** is Read-only by itself.
    9. Do not add **Administration**, **Environments**, **Secrets** or
       **Variables**.
    10. Click **Generate token**. Then click the copy button next to the token.

    Part B. Give it to `gh`. In PowerShell, run this line. It reads the
    token from the clipboard, so the token is not shown:

    ```powershell
    Get-Clipboard | gh auth login --hostname github.com --git-protocol https --with-token
    ```

    11. Then run `Set-Clipboard -Value ' '` to clear the clipboard.
    12. Tell the build session that it is done.

    - What waits: the probe of SF-WORKER-ADMIN-TOKEN-1, then action 14.

16. **Make the decider GitHub App and install it; the key comes later**
    (SF-DECIDER-SOURCE-1, design section 5, The decider's identity).
    - What was found: the decider answers the job facts of each new job.
      The coordinator counts an answer only from an account that no other
      role uses. A cloud scheduled task posts as your GitHub user, as a
      builder does. So today no decider answer counts, and each new job waits
      for you, also when all its job facts are on labels.
    - The plan: one GitHub App of yours is the decider's identity. A
      workflow on main makes a token of the App and writes the answer with
      it. Only that workflow can read the App's key.
    - The workflow is `.github/workflows/factory-decider.yml`
      (SF-DECIDER-WORKFLOW-1). The bootstrap writes it in a public target. A
      private target gets no decider workflow yet
      (SF-DECIDER-PRIVATE-POOL-1).
    - This action has three parts. Do part 1 now. Part 2 waits. Part 3
      comes after part 2. Part 4 is only for a fault.
    - Part 1 makes the App and installs it on the target. It holds no
      secret.
    - **Do not start part 2 yet.** Part 2 puts the App's key in the target.
      It waits for two things:
      - a public target, or GitHub Pro or Team for a private target. GitHub
        Free has environment secrets only in public repositories (GitHub,
        Deployments and environments, read 2026-12-14);
      - SF-WORKER-ADMIN-TOKEN-1, while any work type on your PC is on, of
        any role. A worker on your PC uses your account, which is an admin
        of the repository. Such a worker can change the setting that guards
        the key and read the key. Since 2026-12-16 a new install sets no
        work type on your PC (SF-WORKTYPE-STARTER-SET-1). An older install
        set the Claude reviewers on your PC, and then this wait applies. The build session
        tells you when the line Worker admin rights of `Test-SfFactoryReady`
        says Passed.
    - Use a new App for the decider. Do not use the reviewer App of action
      11 or the merge App of action 14. The guard refuses a verdict from the
      decider's account when the factory merges by itself.
    - The build session never handles the key. Only you hold it.

    Part 1, A. Make the App (GitHub, Registering a GitHub App, read
    2026-11-29):

    1. On GitHub, click your profile picture. Then click **Settings**.
    2. In the left sidebar, click **Developer settings**. Then click **GitHub Apps**.
    3. Click **New GitHub App**.
    4. In **GitHub App name**, type `<your-login>-factory-decider`. GitHub
       says: "The name cannot be longer than 34 characters." Write the name down.
    5. In **Homepage URL**, type the URL of the target repository.
    6. Clear **Active** under **Webhook**. Then the App gets no webhook events.
    7. Under **Repository permissions**, set **Contents** to **Read-only**.
       The decider reads the item file.
    8. Set **Issues** to **Read and write**. The decider reads the job
       ticket and writes its answer as a comment.
    9. **Metadata** is **Read-only** by itself. Keep every other permission
       at **No access**.
    10. Under **Where can this GitHub App be installed?**, select **Only on this account**.
    11. Click **Create GitHub App**.
    12. Write down the **App ID** of the new App.

    Part 1, B. Install the App on the target (GitHub, Installing your own
    GitHub App, read 2026-11-29):

    13. On the **Edit** page of the App, click **Install App**.
    14. Click **Install** next to your account.
    15. Select **Only select repositories**. Then select the target repository only.
    16. Click **Install**.

    If the App is already installed on another repository, do these steps
    in the place of steps 13 to 16 (GitHub, Reviewing and modifying installed
    GitHub Apps, read 2026-12-30): click your profile picture, then
    **Settings**. Under **Integrations**, click **Applications**. Click
    **Installed GitHub Apps**. Next to the App, click **Configure**. Keep
    **Only select repositories**. In the **Select repositories** list, add
    the target. Click **Save**.

    17. In the build session, give the App name and the App ID. Do not give
        a key: there is none yet.

    Part 2. Put the key where only the decider workflow can read it. Start
    it only when both conditions above are met (GitHub, Managing private
    keys for GitHub Apps, read 2026-11-29; Deployments and environments,
    read 2026-12-14):

    Do steps 19 to 23 and step 25 first. Then do steps 18, 24 and 26. So the
    key file is on your PC for a short time only.

    18. On the **Edit** page of the App, in the left sidebar, click
        **Credentials**. Then click **Key pairs**. Click **New key**. Your PC
        gets a PEM file.
    19. In the target repository, click **Settings**. In the left sidebar,
        click **Environments**. Then click **New environment**.
    20. Type `factory-decider`. Then click **Configure environment**.
    21. In **Deployment branches and tags**, select **Selected branches and tags**.
    22. Click **Add deployment branch or tag rule**. In **Ref type**, keep **Branch**.
        Do not select **Tag**. Type `main`. Click **Add rule**.
    23. Clear **Allow administrators to bypass configured protection rules**.
        Click **Save protection rules**.
    24. Under **Environment secrets**, click **Add environment secret**. In
        the name, type `FACTORY_DECIDER_KEY`. In the value, paste all the
        text of the PEM file. Click **Add secret**.
    25. Under **Environment variables**, click **Add environment variable**.
        In the name, type `FACTORY_DECIDER_APP_ID`. In the value, type the
        App ID of step 12. Click **Add variable**.
    26. Delete the PEM file from your PC. If you need a key again, make a new key.
    27. Tell the build session that part 2 is done. Do not give the key.

    Part 3. Give the decider workflow a Claude credential, and accept the
    work type. This part starts the use of your Claude plan or your API
    credit:

    28. Choose one credential. Do not add both. With both, the workflow uses
        the plan token.
        - Your Claude plan: open a PowerShell window from the Start menu. Do
          not use the terminal of the Claude app, because the session can read
          it. In the window, type
          `claude setup-token` and press Enter. Do the steps that it shows.
          Copy the token that it prints. The token lasts one year (Claude
          Code, Authentication, read 2026-12-28).
        - Claude API credit: copy an API key of the Claude Console. The
          settings file must also have `claudeApiUsdPerMonth` above 0. With
          0, the workflow starts no model.
    29. In the target repository, click **Settings**. In the left sidebar,
        click **Environments**. Then click `factory-decider`.
    30. Under **Environment secrets**, click **Add environment secret**. In
        the name, type `CLAUDE_CODE_OAUTH_TOKEN` for the plan token, or
        `ANTHROPIC_API_KEY` for the API key. Paste the value. Click
        **Add secret**. Do not make it a repository secret: a workflow on any
        branch can read a repository secret.
    31. Wait until the pull request of the bootstrap is merged. Then the file
        `.github/workflows/factory-decider.yml` is on main. Wait also until
        the settings file on main has the `decider` source (below).
    32. On GitHub, open `.factory/work-types.json` of the target on main.
        Click the pencil (**Edit this file**). Find `"key": "decider-workflow"`.
        In that entry, change `"ownerAcceptsUnproven": false` to `true`.
        Click **Commit changes**, and make a pull request. Merge it.
    33. Tell the build session that part 3 is done. Do not give the
        credential.

    - Step 32 says that you accept a decider that is not proven. After it,
      each new job at To sort can start one run of the model.
    - An older install has the entry with `"proof": "not-built"`, or has no
      such entry. Then do not do step 32. The build session changes the
      entry in a pull request, and runs the bootstrap again for the workflow
      file. You read the pull request and merge it.
    - What limits the use: one run for each question, 10 turns of the model,
      and 10 minutes. Nothing counts the use, and nothing stops it at a limit
      for each month (SF-DECIDER-SPEND-1).
    - To cancel the plan token before its year ends, open
      https://claude.ai/settings/claude-code (the output of
      `claude setup-token` gives this address, 2026-12-30). Revoke the token
      there. Then delete the secret `CLAUDE_CODE_OAUTH_TOKEN` of the
      environment. Do this when a test target is not used any more.
    - To stop the decider, change `"on"` of that entry to `false`. Then each
      new job waits for you again.
    - When a job shows a fault of the decider, for example after the plan
      token is too old, do the repair of part 4.

    - After part 2, the build session writes the App as the `decider`
      source of the settings file: the login `<decider-app-slug>[bot]` and
      the GitHub App `<decider-app-slug>`. Then the line Decider identity of
      `Test-SfFactoryReady` says Passed.
    - Not verified: the login of a comment that the App writes, and that the
      branch rule of step 22 keeps the key from a run on a job branch. The
      sandbox run of SF-DECIDER-SOURCE-1 measures both.
    - If a worker had admin rights at any time while the key existed, make a
      new key and delete the old one (step 18, and **Delete** next to the
      old key on the same page).
    - What waits: the sandbox run of SF-DECIDER-SANDBOX-1 and
      SF-DECIDER-SOURCE-1, and each job fact that the decider gives.

    Part 4. When the decider workflow has a fault. Do this only when a job
    shows one of the two faults below.

    To see the run (GitHub, Using workflow run logs, read 2026-12-28): in the
    target repository, click **Actions**. In the left sidebar, click
    **Factory decider**. Click the run whose name holds the number of the job
    ticket: `Factory decider: job <number>, question <id>`.

    Fault A. The job waits for you, and its status says that the decider is
    not sure. The answer comment of the decider GitHub App says: "The step of
    the decider workflow that runs the model failed, so the decider is not
    sure." The factory does not know why the step failed.

    34. In the run, click the job **Answer**. Open the step **Run the model**.
        Read why it failed. The job itself shows no failure. Possible causes
        are a plan token that is too old, a limit of your Claude plan or API
        credit, and a failed install. Claude Opus 5.6 adds two causes. Your
        organization does not keep data for 30 days, or the Claude Code of
        the workflow is too old for the model
        (SF-DECIDER-ACTION-VERSION-1).
    35. Correct the cause. For a new token, do steps 28 to 30 again.
    36. Wait until 30 minutes after the question. The run shows its start
        time.
    37. On the job ticket, find the answer comment of the decider GitHub App.
        Delete that comment.
    38. Then remove the label `factory:needs-owner` from the job ticket. The
        coordinator asks the decider again in its next run.

    - Do step 37 before step 38. With the answer still there, the coordinator
      adds the label again.
    - If you do step 38 too early, the coordinator asks nothing yet. The first
      coordinator run after the 30 minutes asks again. A comment that you
      write on the job ticket starts a run.
    - Steps 36 to 38 are also the repair when the answer comment has one of
      these sentences. Correct the cause first:
      - "The environment factory-decider holds no Claude credential, so the
        model did not run." Do steps 28 to 30.
      - "The settings file allows no Claude API spend, so the model did not
        run." Set `claudeApiUsdPerMonth` above 0 in the settings file, or use
        the plan token (step 28).
      - "The decider could not read the data of the job, so the model did not
        run." Tell the build session what the run shows.
      - "The factory could not read if the model ran, so the decider is not
        sure." Tell the build session what the run shows.
      - "The job ticket text does not name one item file." Correct the text of
        the job ticket.
      - "The default branch does not have the item file of the job ticket."
        Merge the item file to main, or correct the text of the job ticket.
      - "The decider could not read the item file." Tell the build session
        what the run shows.
      - "The decider could not read the definitions of complexity in the
        settings file." Correct the settings file on main.
      - "The factory could not read the answer of the model, so the decider is
        not sure." The model ran. To ask it again, do steps 36 to 38.
      - "The reason of the model was not one plain sentence, so the decider is
        not sure." The model ran. To ask it again, do steps 36 to 38.

    Fault B. The status of the job says: "The decider did not answer in 30
    minutes." Or the job stays at To sort, and its status says that the job waits for
    the answer (SF-DECIDER-NO-ANSWER-RUN-1). One cause is an App key that is
    missing or wrong. Then the model already used your Claude plan or API
    credit, and no answer came.

    39. In the run, see if the job **Post** failed at the step **Make a token
        of the decider GitHub App for this repository only**. If it did not,
        tell the build session what the run shows.
    40. Compare the variable `FACTORY_DECIDER_APP_ID` with the App ID of step
        12. Correct it if it differs.
    41. Make a new key and put it in the environment (steps 18, 24 and 26).
        On the page of step 18, delete the old key.
    42. Wait until 30 minutes after the question. If the job ticket does not
        have the label `factory:needs-owner`, write a comment on it. The
        comment starts a coordinator run, and that run adds the label.
    43. Remove the label `factory:needs-owner`. The coordinator asks the
        decider again. There is no answer comment to delete.

17. **Keep the token that starts the Copilot cloud agent in an environment
    that only the default branch can use** (SF-COPILOT-AGENT-START-NO-PC-1,
    design section 7, How the Copilot cloud agent starts, The environment).
    - What was found: any account with write access can read a repository
      secret. A worker can push a workflow to its own branch and read it.
      With your token, it could act as you and merge past the guard.
    - **Do not keep the token as a repository secret.** If you made
      `FACTORY_COPILOT_START_TOKEN` as a repository secret, delete it
      (Settings, Secrets and variables, Actions, Repository secrets).
    - **Do not start this action yet on a target where a work type on your
      PC is on.** An admin can change the environment. The same wait as
      action 14 applies (SF-WORKER-ADMIN-TOKEN-1).
    - **Never give the token to the factory, to an agent or to a chat.**
      The factory never asks for it and never reads it. You put it in the
      environment yourself.
    - Make the token first, on your own GitHub account:
      1. Make a fine-grained personal access token. On GitHub, open your
         profile picture, then Settings, then Developer settings.
      2. Open Personal access tokens, then Fine-grained tokens, then
         Generate new token.
      3. Give the token a name, for example `factory-copilot-start`.
      4. Select an expiry date. Write the date down. The factory does not
         warn you before it expires yet (SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1).
      5. Under Repository access, select Only select repositories. Select
         the target repository only.
      6. Under Repository permissions, set Actions, Contents, Issues and
         Pull requests to Read and write. Metadata is Read-only.
      7. Give no other permission. Click Generate token, and copy the token.
      - The permissions come from GitHub's page for an assignment to
        Copilot (design section 7, read 2026-12-15).
      - Not verified: the names of the menus and buttons. GitHub's page for
        personal access tokens was not read in
        SF-COPILOT-AGENT-START-BOOTSTRAP-1. If GitHub shows other names, use
        the same choices.
    - Then the environment, in the target on GitHub:
      1. Open Settings, then Environments, then New environment.
      2. Type the name `factory-copilot-start`, then click Configure
         environment.
      3. Under Deployment branches and tags, select Selected branches and
         tags.
      4. Click Add deployment branch or tag rule. Select the type Branch,
         type the name of the default branch (for example `main`), and click
         Add rule. Add no other rule.
      5. Under Environment secrets, click Add environment secret. Type the
         name `FACTORY_COPILOT_START_TOKEN`, paste the token, and click Add
         secret.
      6. Run `Test-SfFactoryReady -Repository <owner>/<repo>`. The line
         Copilot start must say Passed.
      7. Merge or close the open bootstrap pull request, if there is one.
         Then run the bootstrap again. Its new pull request adds the workflow
         `factory-copilot-start.yml` and the scripts of the Copilot cloud
         agent. Until the line is Passed, the bootstrap writes neither.
    - A private target on GitHub Free has no environment secrets. There the
      Copilot cloud agent cannot start with no PC. Make the target public,
      or use GitHub Pro, Team or Enterprise, or use a PC builder.
    - Not verified: that a workflow on a job branch gets no secret of the
      environment. SF-COPILOT-AGENT-START-TOKEN-PROBE-1 measures it in the
      sandbox first.
    - What waits: every start of the Copilot cloud agent with no PC, and the
      sandbox run of SF-COPILOT-AGENT-START-NO-PC-1.


20. **Limit comments to collaborators in each public target, and set the limit
    again before it ends** (SF-STRANGER-RUNS-1, design section 13, The
    comment limit).
    - Why: in a public repository, any GitHub account can comment on a job
      ticket. A comment can start a coordinator run.
    - Do this, first in `factory-sandbox-public`:
      1. Open the **Settings** of the repository on GitHub.
      2. Open **Moderation options**, then **Interaction limits**.
      3. Select the limit to repository collaborators, for 6 months.
      4. Run `Test-SfFactoryReady -Repository <owner>/<repo>`. The line
         Comment limit names the day when the limit ends.
      5. Put that day in your calendar. GitHub keeps the limit for at most 6
         months. Then every account can comment again. Set it again before
         that day.
    - The limit also stops new issues and new pull requests of other
      accounts.
    - The factory only reads the limit. It never sets it.
    - Not known: whether the GitHub Apps of the factory can still comment
      under the limit. Nobody measured it. The exact words of the page on
      GitHub are not verified.
    - What waits: SF-STRANGER-RUNS-SANDBOX-1.

21. **Decide which more files that give an agent its rules get the review and the security pass, and how a change to a rule file is judged**
    (SF-OWN-RULES-RISKY-PATH-2).
    - Question 1: three groups of files are not on the list of risky paths of
      AGENTS.md section 5. A change to them can be read as a change to
      documents only, with no review. The groups are:
      1. the agent files that the install writes into a target (the builder,
         the reviewer and the security reviewer);
      2. the decider's prompt;
      3. the rule files of other agent tools, and a rule file in a subfolder.
      - The choices: add the three groups to the list, or leave the list as it
        is. The build session recommends to add them.
    - Question 2: a reviewer can read its rules from the branch that it
      reviews. So a rule that the branch makes weaker can judge itself.
      - The choices: the reviewers judge a rule file by its text before the
        branch, or they work as today. The build session recommends the first
        choice.
    - Question 3: must the skill of the security pass name the defects of a
      rule file, for example a new tool of a saved agent?
      - The choices: name them, or leave the skill as it is. The build session
        recommends to name them, as things to look at and not as sure defects.
    - Question 4: a review asks for a new entry in the review-traps skill,
      and the branch adds it after the verdict. Does the branch need a full
      review again?
      - The choices: a full review, or only the check of that diff. The build
        session recommends the check of that diff, and the security pass.
    - What waits: nothing. Until you decide, the rules stay as they are.

22. **Set the model of each Claude cloud scheduled task to the newest Claude Opus**
    (SF-MODEL-NEWEST-1, design section 7, The newest Claude model).
    - What was found: a cloud scheduled task can hold the name of a model family
      in place of one version. Then Anthropic decides the version, and each new
      session uses the newest one.
    - A target from before this change also keeps the old text, for example
      "Claude Opus 5.6", in its own `.factory/work-types.json`. The bootstrap
      never changes that file in a target that has one. The control panel shows
      that text as the model asked for. So change both: the tasks and the file.
    - Who does it: the build session does it for the sandbox. For your own
      target, you do it, because no factory code changes a cloud scheduled task
      or the registry of a target.
    - Do all the steps between the same two jobs, while no worker runs.

    1. Open the list of tasks: https://claude.ai/code/routines.
    2. Write down each task of the target: the builder, the reviewer, the
       security reviewer, and the coordinator if you use that one.
    3. In Claude Code, run `/schedule update`.
    4. For each task, ask Claude to set the model field
       `job_config.ccr.session_context.model` to `opus`.
    5. Ask Claude to read the task back. The field must hold `opus`, with no
       version.
    6. In the target, open `.factory/work-types.json`. Find each of these work
       types that the file has: `claude-cloud-builder`, `claude-cloud-reviewer`,
       `claude-cloud-security-reviewer`, `routines-coordinator` and
       `routine-decider`.
    7. In each one, write "Newest Claude Opus" in the field `model`. Change no
       other work type. If your `claude-cloud-builder` runs through Claude
       Managed Agents, keep one exact id there: that route has no newest.
    8. Open a pull request with this change, and merge it before the next job
       starts.
    9. Open a job in the control panel. For a cloud worker, **Models** must say
       "Asked for: Newest Claude Opus".

    - To lock one version, use its exact id in step 4, for example
      `claude-opus-5-6`. Write the same id in step 7, in place of "Newest Claude
      Opus".
    - The model selector on claude.ai is not checked for a family with no version.
    - What waits: nothing. A task that holds a version keeps that version. If you
      change only the tasks, the control panel still names the old model as the
      model asked for.

23. **Update each target that has Claude Code cloud scheduled tasks for its workers, in this order**
    (SF-CI-AFTER-REVIEW-1, design section 14.5, An update of the factory).
    - Why: the pull request of a job now opens after the review. The session of
      the last reviewer opens it, so its task needs the new prompt.
    - Do this for each target:
      1. If the target uses the GitHub Actions coordinator, merge the pull
         request with the new copy of the module first.
      2. Then paste the three new prompts into the cloud scheduled tasks for the
         builder, the reviewer and the security reviewer.
         `src/routines/README.md` says how.
    - Between the two steps, no session opens the pull request. With the GitHub
      Actions coordinator, the job waits for you 15 minutes after the review.
      The status comment gives the steps.
    - If you do step 2 first, each job waits for you after its review.
    - What waits: SF-ACTIONS-HOST-PR-SANDBOX-1.
    - **The tables of what a reviewer read** (SF-REVIEW-READS-ALL-1). A reviewer
      now names each changed file in its report. The factory refuses a report
      that leaves out a file. For each target, do these steps between step 1
      and step 2 above:
      1. In a pull request of the target, delete the older files
         `.claude/agents/factory-builder.md`,
         `.claude/agents/factory-reviewer.md` and
         `.claude/agents/factory-security-reviewer.md`. If you changed one, keep
         it, and add the new rules by hand.
      2. Merge that pull request. Run the bootstrap again. Merge its pull
         request.
      Step 2 above then pastes the new prompts.
      Do these steps while no worker runs: a worker needs its file.
    - If you do not do this, the jobs go on. The command refuses the first report
      of each review, and tells the reviewer what is missing. If a
      report that passes is refused two times, the job waits for you.

## Done

- 2026-12-24: the owner decided that a change to the rule files of this
  repository gets the review and the security pass (SF-OWN-RULES-RISKY-PATH-1).
  This closes open item 19. AGENTS.md section 5 names `CLAUDE.md`, `AGENTS.md`
  and `.claude/` since 2026-12-24.
- 2026-12-24: private vulnerability reporting is on for software-factory
  (action 18, SF-PRIVATE-REPORTING-1). Measured: GitHub's REST
  interface answered `"enabled": true`. Not measured: nobody opened the
  report form as a reporter.
- 2026-12-10: the owner said yes to a Windows CI job (old action 9). It costs
  no money, because the repository is public (SF-OWNER-DECISIONS-1).
  SF-CI-WINDOWS-1 built it on 2026-12-24.
- 2026-12-10: the owner chose the MIT licence (action 6). SF-SHARING-FILES-1
  added `LICENSE`, `SECURITY.md` and `CONTRIBUTING.md` on 2026-12-24.
- 2026-12-10: the owner decided that a change to the agent guide or to a
  prompt gets the review and the security pass (SF-AGENT-GUIDE-RISKY-PATH-1).
  This closes open item 13. AGENTS.md section 5 names both since 2026-12-24.
- 2026-11-29: the owner made software-factory public. Measured after: the
  coordinator cloud scheduled task could be made and cloned both
  repositories (before, claude.ai answered HTTP 403). This closes the old
  action to let the Claude GitHub App read software-factory.
- 2026-11-29: the owner set fork pull request workflows to "Require approval
  for all external contributors" and made the ruleset "protect main" (active:
  a pull request and a passing `CI result` are required; no approval needed;
  no force push; no deletion). The next merge (pull request 41) worked under
  it.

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