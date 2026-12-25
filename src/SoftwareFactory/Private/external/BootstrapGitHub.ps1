# The bootstrap's reads and writes (design section 13; SF-BOOTSTRAP-1; CLAUDE.md
# hard rule 2). Every GitHub call goes through Invoke-SfGitHubRest.
#
# Sources, read 2026-11-28:
# - Create a tree: an entry takes "content" instead of "sha"; base_tree keeps
#   every other file (https://docs.github.com/en/rest/git/trees#create-a-tree).
# - Create a reference: ref (refs/heads/...) and sha
#   (https://docs.github.com/en/rest/git/refs#create-a-reference).
# Measured 2026-11-29 in the sandbox (SF-BOOTSTRAP-1): GitHub answers HTTP 409
# for the tree of a repository with no commit. Not verified: what it answers
# there for the head of the default branch (SF-BOOTSTRAP-PIN-SANDBOX-1), and
# whether the Copilot coding agent shows in the assignees list.
#
# One commit for the whole run (SF-BOOTSTRAP-BASE-RACE-1): the read takes the
# head of the default branch once, reads the files at that commit, and the
# pull request is built on it, never on a push that the plan did not see.
#
# The bootstrap never pushes to the default branch: it makes ONE new branch,
# factory/bootstrap, with ONE commit, and opens ONE pull request. It never
# changes or deletes a reference (no such call is on the list, Get-SfGitHubWriteShape).
# When the pull request of an earlier run is merged and its branch is still
# there, the new branch has the next free name of Get-SfBootstrapBranchName
# (SF-BOOTSTRAP-BRANCH-REUSE-1). No commit is lost: no branch moves or goes.
# It makes at most one issue: the control issue (SF-INSTALL-NOVICE-1).

function ConvertTo-SfRestPath {
    <# A repository path with each folder name escaped for a URL. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)
    ($Path -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
}

function Get-SfLocalTools {
    <# Which of gh, Claude Code and GitHub Copilot CLI are on PATH on this PC. #>
    [CmdletBinding()]
    param()
    @{
        gh         = [bool](Get-Command -Name 'gh' -CommandType Application -ErrorAction SilentlyContinue)
        claudeCode = [bool](Get-Command -Name 'claude' -CommandType Application -ErrorAction SilentlyContinue)
        copilotCli = [bool](Get-Command -Name 'copilot' -CommandType Application -ErrorAction SilentlyContinue)
    }
}

function Get-SfCopilotCodingAgentState {
    <#
        found, not-found or not-known: whether the assignees of the target
        list the Copilot coding agent. To prove (design section 13, step 2):
        SF-COPILOT-AGENT-1 measured that an assignment answer lists the agent
        as Copilot; that the assignees list shows it is not measured yet.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository)
    try { $assignees = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/assignees" -Paginate) }
    catch { return 'not-known' }
    $logins = @($assignees | ForEach-Object { [string]$_['login'] })
    if (@($logins | Where-Object { $_ -in 'Copilot', 'copilot-swe-agent', 'copilot-swe-agent[bot]' }).Count) { return 'found' }
    'not-found'
}

function Read-SfBootstrapHead {
    <#
        The commit the bootstrap plans from: Commit (the head of the default
        branch, read once) and Tree (its tree id). $null when the repository
        has no commit. An id that is missing or malformed throws Not known:
        nothing falls back to a read by the branch name, because the branch
        can move between two reads (SF-BOOTSTRAP-BASE-RACE-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Branch)
    $name = ConvertTo-SfRestPath $Branch
    try { $ref = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/ref/heads/$name" }
    catch {
        $refError = $_
        if ($refError.Exception.Message -notmatch 'HTTP 40[49]\b') { throw }
        # Only HTTP 409 for the tree is measured as "no commit", so the tree
        # decides. Its files are never used: they have no commit id.
        try { $null = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/trees/$name" }
        catch { if ($_.Exception.Message -match 'HTTP 409\b') { return $null } }
        throw $refError
    }
    $commit = $ref.object.sha
    if (-not (Test-SfCommitId $commit)) { throw "Not known: GitHub gave no commit id for the head of $Branch in $Repository." }
    @{ Commit = $commit; Tree = (Get-SfBootstrapTreeId -Repository $Repository -Commit $commit) }
}

function Get-SfBootstrapTreeId {
    <# The tree id of one commit. A missing or malformed id throws Not known. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Commit)
    $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/commits/$Commit"
    $tree = $answer.tree.sha
    if (-not (Test-SfCommitId $tree)) { throw "Not known: GitHub gave no file tree for the commit $Commit in $Repository." }
    $tree
}

function Read-SfBootstrapFileText {
    <#
        The text of one file at one commit. An answer with no content is Not
        known, never an empty text. An empty content is an empty file only
        when the answer also says size 0 (review of SF-BOOTSTRAP-BASE-RACE-1).
        With -AllowNoText, a file with no text gives $null in place of the
        stop: the caller must read $null as Not known. A failed read still
        throws.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Commit, [switch]$AllowNoText)
    $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/contents/$(ConvertTo-SfRestPath $Path)" -Query @{ ref = $Commit }
    $content = if ($answer -is [System.Collections.IDictionary]) { $answer['content'] } else { $null }
    $base64 = if ($content -is [string]) { $content -replace '\s', '' } else { '' }
    if (-not $base64 -and ($content -isnot [string] -or $answer['size'] -ne 0)) {
        if ($AllowNoText) { return $null }
        throw "Not known: GitHub gave no text for the file $Path at the commit $Commit in $Repository."
    }
    [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($base64))
}

function Read-SfBootstrapCommitTree {
    <#
        Every entry of the file tree of one commit, but the folders: path ->
        mode and object id. $null when GitHub did not give the whole
        list. The table keeps the case of a path: Git holds README.md and
        readme.md as two files.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Commit)
    $treeId = Get-SfBootstrapTreeId -Repository $Repository -Commit $Commit
    $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/trees/$treeId" -Query @{ recursive = '1' }
    if ($answer -isnot [System.Collections.IDictionary] -or $answer['tree'] -isnot [System.Collections.IList] -or $answer['truncated'] -ne $false) { return $null }
    $entries = [hashtable]::new([System.StringComparer]::Ordinal)
    foreach ($entry in @($answer['tree'] | Where-Object { $_['type'] -cne 'tree' })) {
        $entries[[string]$entry['path']] = @{ mode = [string]$entry['mode']; sha = [string]$entry['sha'] }
    }
    $entries
}

function Read-SfBootstrapCommitChange {
    <#
        What one commit changes from its parent: a list of path, status
        (added, modified or removed) and text. $null when a file list is not
        whole. Every read names a commit id or a tree id, so all of it belongs
        to -Commit; the file list of a pull request is read by its number and
        can belong to a later push (SF-BOOTSTRAP-VOUCH-2). A moved file is its
        old path removed and its new path added. An entry that is not a plain
        file (mode 100644, the one mode the bootstrap writes) has no text.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Commit, [Parameter(Mandatory)][string]$Parent)
    $new = Read-SfBootstrapCommitTree -Repository $Repository -Commit $Commit
    $old = Read-SfBootstrapCommitTree -Repository $Repository -Commit $Parent
    if ($null -eq $new -or $null -eq $old) { return $null }
    $facts = [System.Collections.Generic.List[object]]::new()
    # get_Keys(), not .Keys: for a table with an entry named Keys, PowerShell
    # reads .Keys as that entry, and a repository can hold a file named Keys.
    foreach ($path in @($old.get_Keys() | Where-Object { -not $new.ContainsKey($_) })) { $facts.Add(@{ path = $path; status = 'removed'; text = $null }) }
    foreach ($path in @($new.get_Keys())) {
        $now = $new[$path]
        $status = 'added'
        if ($old.ContainsKey($path)) {
            $was = $old[$path]
            if ($now.sha -ceq $was.sha -and $now.mode -ceq $was.mode) { continue }
            $status = 'modified'
        }
        $text = $null
        if ($now.mode -ceq '100644') {
            # No text is $null here: the plan then does not vouch for the pull
            # request, and the rest of the target is still read.
            $text = Read-SfBootstrapFileText -Repository $Repository -Path $path -Commit $Commit -AllowNoText
        }
        $facts.Add(@{ path = $path; status = $status; text = $text })
    }
    # The comma keeps an empty list a list: $null means "could not be read".
    , $facts.ToArray()
}

function Read-SfBootstrapBranch {
    <#
        Which branch names of the bootstrap are in the target
        (SF-BOOTSTRAP-BRANCH-REUSE-1): a list of name and commit (the head
        of the branch as GitHub gave it: Read-SfBootstrapBranchHistory checks
        that it is a commit id). A name that
        answers HTTP 404 is free. Every name is read, because a branch with a
        later name can be there when an earlier one is gone. Any other failed
        read throws.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository)
    foreach ($name in @(Get-SfBootstrapBranchName)) {
        try { $ref = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/ref/heads/$name" }
        catch { if ($_.Exception.Message -notmatch 'HTTP 404\b') { throw }; continue }
        @{ name = $name; commit = $ref.object.sha }
    }
}

function Read-SfBootstrapBranchHistory {
    <#
        Whether the history of the default branch holds the head commit of
        one branch: history (in-default, not-in-default or not-known) and
        reason (why it is not known). -DefaultHead is the commit that the
        plan reads its files at, not the branch name: a merge that comes
        after that read is not in the files, so it must not count. A failed
        read is not-known (SF-BOOTSTRAP-BRANCH-REUSE-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][AllowNull()][object]$BranchHead, [Parameter(Mandatory)][string]$DefaultHead)
    if (-not (Test-SfCommitId $BranchHead)) { return @{ history = 'not-known'; reason = 'GitHub gave no commit id for the branch.' } }
    try { $compare = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/compare/$BranchHead...$DefaultHead" }
    catch { return @{ history = 'not-known'; reason = $_.Exception.Message } }
    $history = Get-SfBootstrapBranchHistory -BranchHead $BranchHead -Compare $compare
    @{ history = $history; reason = $(if ($history -ceq 'not-known') { 'GitHub gave an answer that the bootstrap cannot read.' } else { '' }) }
}

function Read-SfBootstrapCalledFile {
    <#
        Reads into $Files the text of each action that the CI of the target
        calls (Get-SfCiCaller, Read-SfCalledFile), and of each .gitattributes
        file on the path of such an action. A file that gives no text is
        $null, and the plan reads it as Not known. A failed read throws, as
        every read of the target. -Links: each symbolic link and each
        submodule of the target.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Commit, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Paths, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Links, [Parameter(Mandatory)][System.Collections.IDictionary]$Files)
    $source = [pscustomobject]@{ From = 'bootstrap'; Until = $null; Repository = $Repository; Commit = $Commit; Paths = $Paths; Links = $Links; Files = $Files; Index = $null }
    foreach ($caller in @(Get-SfCiCaller -Target @{ paths = $Paths; files = $Files })) {
        $null = Read-SfCalledFile -Path $caller.Path -Tree $caller.Tree -Repository $Repository -Source $source
    }
}

function Read-SfBootstrapCalledText {
    <#
        One called file at the commit of the bootstrap (Get-SfCalledFileText):
        each text that $Source.Files does not have yet goes into it. Files is
        a table that sees case (Read-SfBootstrapTarget).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source, [Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    $have = Get-SfTargetCalledText -Source $Source -Kind $Kind -Path $Path
    # File names the text that is missing, and each turn puts one into Files:
    # the file, and one .gitattributes file for each folder on its path. No
    # other turn is made, also when the names and the table do not agree. The
    # state then stays, and it is Not known.
    $turns = 1 + @(Get-SfPathFolder $Path).Count
    while ($turns-- -gt 0 -and $have.State -cin 'notRead', 'attributesNotRead' -and $have.File -and -not (Test-SfSameKey -Table $Source.Files -Key $have.File)) {
        $Source.Files[$have.File] = Read-SfBootstrapFileText -Repository $Source.Repository -Path $have.File -Commit $Source.Commit -AllowNoText
        $have = Get-SfTargetCalledText -Source $Source -Kind $Kind -Path $Path
    }
    $have
}

function Read-SfBootstrapTarget {
    <#
    .SYNOPSIS
        Reads what the bootstrap plan needs from the target, through the REST interface.
    .DESCRIPTION
        Returns repository, defaultBranch, private (the private field of the
        repository, or $null), hasCommits, headCommit (the commit that
        paths, files and blobs were read at, or $null when there is no
        commit), paths (every file), links (the path of each symbolic link and
        each submodule),
        files (the text of the workflows, the factory files and the backlog
        files), labels, issues (open, not pull requests), and
        openBootstrapPullRequest (with its branch, author, base branch, commits, parent and files,
        and headCommit, the one commit that all of these belong to, or $null
        when they do not belong to one; others names every further open pull
        request from a branch of the bootstrap),
        bootstrapBranches (each branch of the bootstrap that is there: name,
        commit, history and reason; the history is read only when no pull
        request is open) and ghLogin (the account gh runs as). A failed read
        throws: a failed read is never an empty target (hard rule 13). The
        one exception is the history of a branch, which is then not-known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository)
    $owner = $Repository.Split('/')[0]
    $repo = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository"
    $branch = [string]$repo['default_branch']
    if (-not $branch) { throw "Not known: GitHub gave no default branch for $Repository." }
    # A renamed target can still answer to its old name (not verified). The old
    # name would go into the files, and the target's own pull request would
    # not count below, so the run stops and gives the new name
    # (SF-BOOTSTRAP-BRANCH-REUSE-1).
    $fullName = $repo['full_name']
    if ($fullName -isnot [string] -or -not $fullName) { throw "Not known: GitHub gave no full name for $Repository." }
    if ($fullName -ne $Repository) { throw "GitHub now gives $Repository the name $fullName. Run this again with the name $fullName." }

    $head = Read-SfBootstrapHead -Repository $Repository -Branch $branch
    $hasCommits = $null -ne $head
    $paths = @()
    $links = @()
    if ($hasCommits) {
        $tree = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/trees/$($head.Tree)" -Query @{ recursive = '1' }
        # A commit with no files has an empty list. An answer with no list is
        # Not known: the plan would add files that the target already has.
        if ($tree -isnot [System.Collections.IDictionary] -or $tree['tree'] -isnot [System.Collections.IList]) { throw "Not known: GitHub gave no file list for the commit $($head.Commit) in $Repository." }
        if ($tree['truncated'] -eq $true) { throw "Not known: GitHub cut short the file list of $Repository. The bootstrap does not plan from part of the files." }
        $paths = @($tree['tree'] | Where-Object { $_['type'] -eq 'blob' } | ForEach-Object { [string]$_['path'] })
        # The modes are those of "Create a tree" (the page above): 120000 is a
        # symbolic link and 160000 is a submodule (SF-CI-CALLED-FILES-1).
        $links = @($tree['tree'] | Where-Object { $_['mode'] -cin '120000', '160000' } | ForEach-Object { [string]$_['path'] })
    }
    # The blob id of each file of the module copy (SF-ACTIONS-BOOTSTRAP-1):
    # the plan compares the copy with a factory commit by blob id, so it
    # reads no file text of the copy but factory-commit.txt.
    # This table and the table of texts see case. A Git tree can hold ci.yml
    # and CI.yml, and @{} gives one of them the text of the other
    # (SF-CI-CALLED-FILES-1).
    $blobs = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    if ($hasCommits) {
        foreach ($entry in @($tree['tree'] | Where-Object { $_['type'] -eq 'blob' -and ([string]$_['path']).StartsWith('.factory/module/', [System.StringComparison]::Ordinal) })) {
            $blobs[[string]$entry['path']] = [string]$entry['sha']
        }
    }

    $files = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    $wanted = @($paths | Where-Object {
            $_ -match '^\.github/workflows/[^/]+\.ya?ml$' -or $_ -in '.factory/settings.json', '.factory/work-types.json', '.factory/module/factory-commit.txt' -or $_ -match '^docs/backlog/[^/]+\.md$' -or
            # The scripts of the work types, so a second run compares the
            # text the bootstrap wrote (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
            $_ -cmatch '^\.factory/work-types/[^/]+/[^/]+\.ps1$'
        })
    foreach ($path in $wanted) {
        $files[$path] = Read-SfBootstrapFileText -Repository $Repository -Path $path -Commit $head.Commit
    }
    # Each action that the CI calls (SF-CI-CALLED-FILES-1), so the plan and
    # the readiness check can say before the first merge what the guard
    # refuses. A target whose CI calls no file of its own takes no read here.
    if ($hasCommits) { Read-SfBootstrapCalledFile -Repository $Repository -Commit $head.Commit -Paths $paths -Links $links -Files $files }

    $labels = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/labels" -Paginate | ForEach-Object { [string]$_['name'] })
    $issues = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues" -Query @{ state = 'open' } -Paginate |
            Where-Object { -not $_.ContainsKey('pull_request') } |
            ForEach-Object {
                # The author lets the plan take a control issue only from an
                # owner (SF-INSTALL-NOVICE-1).
                $author = if ($_['user'] -is [System.Collections.IDictionary]) { [string]$_['user']['login'] } else { '' }
                @{ number = $_['number']; title = [string]$_['title']; url = [string]$_['html_url']; author = $author; labels = @($_['labels'] | ForEach-Object { [string]$_['name'] }) }
            })
    # The branches first, then the open pull requests of each one: a run that
    # makes its branch and its pull request in between is seen. The first name
    # is always searched (SF-BOOTSTRAP-BRANCH-REUSE-1).
    $branches = @(if ($hasCommits) { Read-SfBootstrapBranch -Repository $Repository })
    $firstName = @(Get-SfBootstrapBranchName)[0]
    $pulls = @(foreach ($name in @(@($firstName) + @($branches | ForEach-Object { $_.name }) | Select-Object -Unique)) {
            foreach ($pull in @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/pulls" -Query @{ state = 'open'; head = "${owner}:$name" } -Paginate)) {
                # The search names the owner, not the repository. The field
                # is in GitHub's OpenAPI description (github/rest-api-description
                # at commit 969698b, "List pull requests", read 2026-12-24).
                $from = Get-SfMergeProofValue -Object $pull -Keys 'head', 'repo', 'full_name'
                if ($from -isnot [string] -or -not $from) { throw "Not known: GitHub did not say which repository holds the branch $name of the pull request #$($pull['number'])." }
                if ($from -eq $Repository) { @{ branch = $name; pull = $pull } }
            }
        })
    # The account gh runs as, and, for an open bootstrap pull request, what
    # the plan needs to say whether the bootstrap made it unchanged: its
    # author, its commits, whether its one commit starts from the default
    # branch, and its files with their text (security pass). The commit list
    # is read by the number of the pull request, so a push can come between
    # two reads. The list counts only when it is the one commit that the pull
    # request had as its head, and all other facts are read from that commit
    # (SF-BOOTSTRAP-VOUCH-2).
    $me = Invoke-SfGitHubRest -Method GET -Path 'user'
    # No login is not known: the plan then vouches for no pull request.
    $login = if ($me -is [System.Collections.IDictionary]) { [string]$me['login'] } else { '' }
    $open = $null
    if ($pulls.Count) {
        $first = $pulls[0].pull
        $number = $first['number']
        $headSha = [string]$first['head']['sha']
        $commits = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/pulls/$number/commits" -Paginate)
        $headCommit = $null
        $parentInDefault = $false
        $fileFacts = $null
        if ($commits.Count -eq 1 -and (Test-SfCommitId $headSha) -and [string]$commits[0]['sha'] -ceq $headSha) {
            $headCommit = $headSha
            if (@($commits[0]['parents']).Count -eq 1) {
                $parentSha = [string]@($commits[0]['parents'])[0]['sha']
                # base...head: "ahead" or "identical" is read as "the default
                # branch holds the parent". Not verified; the sandbox run proves it.
                $compare = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/compare/$parentSha...$(ConvertTo-SfRestPath $branch)"
                $parentInDefault = [string]$compare['status'] -in 'ahead', 'identical'
                if ($parentInDefault) { $fileFacts = Read-SfBootstrapCommitChange -Repository $Repository -Commit $headCommit -Parent $parentSha }
            }
        }
        $open = @{
            number          = $number
            branch          = $pulls[0].branch
            others          = @($pulls | Select-Object -Skip 1 | ForEach-Object { @{ number = $_.pull['number']; branch = $_.branch } })
            url             = [string]$first['html_url']
            author          = [string]$first['user']['login']
            # The branch it merges into, or empty when GitHub gave none.
            base            = $(if ($first['base'] -is [System.Collections.IDictionary]) { [string]$first['base']['ref'] } else { '' })
            headCommit      = $headCommit
            commitCount     = $commits.Count
            parentInDefault = $parentInDefault
            files           = $fileFacts
        }
    }

    foreach ($b in $branches) {
        $answer = if ($open) { @{ history = 'not-known'; reason = 'A bootstrap pull request is open.' } }
        else { Read-SfBootstrapBranchHistory -Repository $Repository -BranchHead $b.commit -DefaultHead $head.Commit }
        $b['history'] = $answer.history
        $b['reason'] = $answer.reason
    }

    @{
        repository               = $Repository
        defaultBranch            = $branch
        # A bool, or $null when GitHub gave none (never read as public).
        private                  = $(if ($repo['private'] -is [bool]) { $repo['private'] } else { $null })
        hasCommits               = $hasCommits
        headCommit               = $(if ($hasCommits) { $head.Commit } else { $null })
        paths                    = $paths
        links                    = $links
        files                    = $files
        blobs                    = $blobs
        labels                   = $labels
        issues                   = $issues
        openBootstrapPullRequest = $open
        bootstrapBranches        = $branches
        ghLogin                  = $login
    }
}

function New-SfGitHubLabel {
    <# Makes one label. It never changes or deletes a label. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][System.Collections.IDictionary]$Label)
    $null = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/labels" -Body @{ name = $Label['name']; color = $Label['color']; description = $Label['description'] }
}

function New-SfBootstrapPullRequest {
    <#
    .SYNOPSIS
        Puts the files into ONE commit on a NEW branch from the commit that
        the plan was made from, and opens ONE pull request.
    .DESCRIPTION
        It refuses a branch that is the default branch, or empty: the
        bootstrap never pushes to the default branch (design section 13). The
        new reference is made with POST, which GitHub refuses when the branch
        is already there; nothing here moves a reference.

        -BaseCommit is headCommit of Read-SfBootstrapTarget. The head of the
        default branch is not read again: it can be a later push that the
        plan did not see (SF-BOOTSTRAP-BASE-RACE-1). A value that is not a
        full commit id is Not known, and nothing is written.

        Returns number, url, commit (the id of the one commit it made, so the
        owner reads which commit to merge; SF-BOOTSTRAP-VOUCH-2) and
        controlIssue. With no full commit id it makes no branch.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Base,
        [Parameter(Mandatory)][AllowEmptyString()][string]$BaseCommit,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Branch,
        [Parameter(Mandatory)][object[]]$Files,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Body,
        # Filled as the calls go: Step (the call in progress, in plain words),
        # Kind (read, write, or check: no call was made), BranchMade, PullRequestMade and
        # ControlIssueNumber. After a throw the caller reads how far it got
        # (SF-BOOTSTRAP-1 review).
        [System.Collections.IDictionary]$Progress = @{},
        # SF-INSTALL-NOVICE-1: the control issue to make first (title, body),
        # and the settings file whose controlIssue gets its number. A second
        # run finds the issue by its title and author, so a timed-out issue
        # write is never made twice by that run.
        [System.Collections.IDictionary]$ControlIssue = $null,
        [string]$SettingsPath = '.factory/settings.json'
    )
    $bare = $Branch -replace '^refs/heads/', ''
    if (-not $bare -or $bare -ceq $Base) { throw "The bootstrap never writes to the default branch. It refused the branch '$Branch'." }
    $Progress['BranchMade'] = $false
    $Progress['PullRequestMade'] = $false
    $Progress['ControlIssueNumber'] = $null
    $Progress['Step'] = 'check the plan before the pull request'; $Progress['Kind'] = 'check'
    if (-not (Test-SfCommitId $BaseCommit)) { throw "Not known: the bootstrap has no commit id of $Base in $Repository to build on." }

    if ($ControlIssue) {
        $settingsFile = @($Files | Where-Object { $_.path -ceq $SettingsPath })
        if ($settingsFile.Count -ne 1) { throw "The bootstrap makes a control issue only with the settings file $SettingsPath in the pull request." }
        $Progress['Step'] = 'make the control issue'; $Progress['Kind'] = 'write'
        $issue = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues" -Body @{ title = [string]$ControlIssue['title']; body = [string]$ControlIssue['body'] }
        $number = [long]$issue['number']
        if ($number -lt 1) { throw 'GitHub gave no number for the control issue.' }
        $Progress['ControlIssueNumber'] = $number
        $Files = @(foreach ($f in $Files) {
                if ($f.path -ceq $SettingsPath) { [pscustomobject]@{ path = $f.path; text = (Set-SfSettingsControlIssue -Text $f.text -Number $number); change = $f.change } }
                else { $f }
            })
    }

    $Progress['Step'] = "read the commit $BaseCommit of $Base"; $Progress['Kind'] = 'read'
    $baseTree = Get-SfBootstrapTreeId -Repository $Repository -Commit $BaseCommit
    # A file to remove (change delete: an update of the module copy,
    # SF-ACTIONS-BOOTSTRAP-1) is an entry with a null sha and no content:
    # "If the value is null then the file will be deleted"
    # (https://docs.github.com/en/rest/git/trees#create-a-tree, read 2026-11-29).
    $entries = @(foreach ($f in $Files) {
            if ($f.change -eq 'delete') { @{ path = $f.path; mode = '100644'; type = 'blob'; sha = $null } }
            else { @{ path = $f.path; mode = '100644'; type = 'blob'; content = $f.text } }
        })
    $Progress['Step'] = 'write the files'; $Progress['Kind'] = 'write'
    $tree = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/git/trees" -Body @{ base_tree = $baseTree; tree = $entries }
    $Progress['Step'] = 'write the commit'; $Progress['Kind'] = 'write'
    $commit = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/git/commits" -Body @{ message = $Title; tree = [string]$tree['sha']; parents = @($BaseCommit) }
    $Progress['Step'] = 'check the commit that GitHub made'; $Progress['Kind'] = 'check'
    if (-not (Test-SfCommitId $commit.sha)) { throw 'GitHub gave no commit id for the commit of the bootstrap.' }
    $Progress['Step'] = "make the branch $bare"; $Progress['Kind'] = 'write'
    $null = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/git/refs" -Body @{ ref = "refs/heads/$bare"; sha = [string]$commit['sha'] }
    $Progress['BranchMade'] = $true
    $Progress['Step'] = 'open the pull request'; $Progress['Kind'] = 'write'
    $pr = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/pulls" -Body @{ title = $Title; head = $bare; base = $Base; body = $Body }
    $Progress['PullRequestMade'] = $true
    [pscustomobject]@{ number = $pr['number']; url = [string]$pr['html_url']; commit = [string]$commit['sha']; controlIssue = $Progress['ControlIssueNumber'] }
}
