# Make an unmocked external call fail as a TEST error, loudly, naming the call
# that escaped.
#
# Tests never call GitHub, Azure or Claude (CLAUDE.md hard rules 2 and 7). In
# an earlier project nothing enforced the same rule at first: one new call
# in a step sent 22 existing tests straight to the real service, and they
# failed with HTTP 404s from it, not from a mock.
#
# The failure that matters is not the noise. A test can PASS because a real
# call succeeded, so the suite reports "verified" having verified nothing - and
# the next escaped call in this repository could be a merge or a label write on
# a real repository.
#
# HOW: each blocked name becomes a GLOBAL FUNCTION that throws. PowerShell looks
# up a function before a cmdlet or an application of the same name, and module
# code sees the global scope, so the module's own calls land here too. A test's
# own Mock of a boundary function still wins inside its block.
#
# WHAT THIS CANNOT BLOCK: a .NET call ([System.Net.Http.HttpClient]) or a call
# through a full path to an executable. tests/unit/Boundary.Tests.ps1 refuses
# those in src/ by reading the code.
#
# Call Block-SfExternalCalls in a test file's BeforeAll, AFTER every
# Import-Module, and Unblock-SfExternalCalls in its AfterAll.
#
# Not named *.Tests.ps1 on purpose: Pester discovers only test files.

function Get-SfBlockedCommand {
    <#
        The names the guard blocks. git is blocked only for the commands that
        reach a remote (Get-SfGitRemoteCall).
        claude and copilot are the tools of the PC workers: the PC command
        reads the sign-in of claude (SF-PC-TOOL-SIGNIN-1), and its boundary
        function finds the tool through Get-Command, so it meets these too.
    #>
    @(
        'gh', 'gh.exe', 'az', 'az.cmd', 'curl', 'curl.exe', 'wget',
        'Invoke-RestMethod', 'Invoke-WebRequest', 'Invoke-AzRestMethod',
        'git', 'git.exe', 'claude', 'claude.exe', 'claude.cmd', 'copilot', 'copilot.exe', 'copilot.cmd'
    )
}

function Get-SfGitRemoteVerb {
    <#
        The git commands that reach a remote, or send mail, each time they
        run. The last ones are the parts that git push and git fetch use.
    #>
    @(
        'push', 'fetch', 'pull', 'clone', 'ls-remote', 'request-pull', 'send-email', 'imap-send', 'svn', 'p4',
        'fetch-pack', 'send-pack', 'http-fetch', 'http-push', 'remote-http', 'remote-https', 'remote-ftp', 'remote-ftps', 'remote-ext', 'remote-fd'
    )
}

function Get-SfGitRemoteCall {
    <#
    .SYNOPSIS
        The git command that reaches a remote ('push', 'remote update'), or
        nothing for local git. The one rule for this guard and for the scan of
        tests/unit/Boundary.Tests.ps1 (SF-GATES-2: each had its own list, and
        the two missed the same commands).
    .PARAMETER Words
        The words after git, in order. $null stands for a word whose value is
        not known: it is never a verb, and it can be the value of an option.
        Only the scan has unknown words. The guard drops each $null before it
        asks, as PowerShell does before it runs git.
    .NOTES
        A doubt counts as a remote call, because a false alarm is the safe
        direction: "git archive HEAD -- --remote" and "git remote add -tfoo"
        are local, and they count.
    #>
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowNull()][AllowEmptyString()][object[]]$Words)

    # The verb is the first word that is neither an option nor the value of an
    # option that takes one: in "git -C dir push" the verb is push, not dir
    # (found by the SF-SCAFFOLD-1 review).
    $verb = $null
    $skipNext = $false
    $after = @()
    for ($i = 0; $i -lt $Words.Count; $i++) {
        $word = $Words[$i]
        if ($skipNext) { $skipNext = $false; continue }
        if ($word -cin '-C', '-c', '--git-dir', '--work-tree', '--namespace', '--super-prefix', '--config-env', '--attr-source', '--shallow-file') { $skipNext = $true; continue }
        if ($word -like '-*') { continue }
        # An unknown word becomes the empty text: no verb.
        $verb = [string]$word
        # By index: Select-Object -Skip does not count a $null. An unknown word
        # stays as an empty one: "git remote show $name" has a name.
        $after = @(for ($j = $i + 1; $j -lt $Words.Count; $j++) { [string]$Words[$j] })
        break
    }
    if (-not $verb) { return }
    if ($verb -in (Get-SfGitRemoteVerb)) { return $verb }

    # These commands reach a remote only with some second word or option.
    $plain = @($after | Where-Object { $_ -notlike '-*' })
    $second = $plain[0]
    if ($verb -eq 'archive') {
        if (@($after -cmatch '^--remote(=|$)').Count) { return 'archive --remote' }
    }
    elseif ($verb -in 'submodule', 'submodule--helper') {
        # update clones a submodule that is not there, also without --remote.
        if ($second -in 'update', 'add', 'clone') { return "$verb $second" }
    }
    elseif ($verb -eq 'lfs') {
        if ($second -in 'pull', 'push', 'fetch', 'clone', 'lock', 'unlock', 'locks') { return "lfs $second" }
    }
    elseif ($verb -eq 'subtree') {
        if ($second -in 'push', 'pull', 'add') { return "subtree $second" }
    }
    elseif ($verb -eq 'maintenance') {
        # The prefetch task fetches from each remote. A schedule runs it.
        if ($second -eq 'start' -or @($after -match 'prefetch|^--schedule').Count) { return "maintenance $second" }
    }
    elseif ($verb -eq 'remote') {
        $reaches = switch ($second) {
            'update'   { $true }
            'prune'    { $true }
            # With no name it lists the names, and -n asks no remote.
            'show'     { $plain.Count -gt 1 -and $after -cnotcontains '-n' }
            'add'      { @($after -cmatch '^(-[a-z]*f|--f)').Count -gt 0 }
            'set-head' { @($after -cmatch '^(-a|--a)').Count -gt 0 }
        }
        if ($reaches) { return "remote $second" }
    }
}

function Get-SfExternalGuardBody {
    <#
        The body that stands in for one blocked command: it throws a test error
        that names the command. "Something called out" is not actionable;
        "gh escaped its mocks" is.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    if ($Name -in 'git', 'git.exe') {
        # Local git is a fact source for tests (git ls-files). Only the
        # commands that reach a remote are blocked. The two functions of the
        # rule go into the body as text: a module that calls git sees the
        # global scope, and not the functions of the test file.
        $rule = 'Get-SfGitRemoteVerb', 'Get-SfGitRemoteCall' | ForEach-Object { "function $_ {$((Get-Command $_ -CommandType Function).Definition)}" }
        return [scriptblock]::Create(($rule -join "`n") + "`n" + {
            # As PowerShell gives them to git: each item of a list is its own
            # word, and a $null word is dropped (measured 2026-12-24, 7.5.4).
            $words = @($args | ForEach-Object { $_ } | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
            $verb = Get-SfGitRemoteCall -Words $words
            # An empty word: git gets it, or PowerShell drops it, by the
            # setting PSNativeCommandArgumentPassing. Both readings count.
            if (-not $verb) { $verb = Get-SfGitRemoteCall -Words @($words | Where-Object { $_ }) }
            if ($verb) {
                throw "EXTERNAL-GUARD: 'git $verb' reached a real remote. Unit tests never call GitHub (CLAUDE.md hard rule 2) - mock the boundary function in src/SoftwareFactory/Private/external/."
            }
            $real = Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1
            & $real.Source @args
        }.ToString())
    }
    [scriptblock]::Create(@"
throw "EXTERNAL-GUARD: '$Name' reached the real service. Unit tests never call GitHub, Azure or Claude (CLAUDE.md hard rule 2) - mock the boundary function in src/SoftwareFactory/Private/external/. A test that reaches the service can PASS because the call succeeded, which means the suite verified nothing."
"@)
}

function Block-SfExternalCalls {
    <#
    .SYNOPSIS
        Make every blocked command a global function that throws a test error,
        plus every Az cmdlet the session can see.
    #>
    [CmdletBinding()]
    param()
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($n in Get-SfBlockedCommand) { $names.Add($n) }
    # Az cmdlets, when the Az module is installed on this machine: found by
    # their noun, never listed by hand, so a new one is blocked too.
    foreach ($c in @(Get-Command -Noun 'Az*' -ErrorAction SilentlyContinue | Where-Object CommandType -in 'Cmdlet', 'Function')) {
        if ($c.Name -ne 'Get-AzContext') { $names.Add($c.Name) }
    }
    foreach ($n in ($names | Sort-Object -Unique)) {
        Set-Item -Path "function:global:$n" -Value (Get-SfExternalGuardBody -Name $n)
    }
    # Get-AzContext reads the local session only, but a test that passes only
    # because somebody is signed in has verified nothing. Every machine looks
    # like one that is not signed in.
    Set-Item -Path 'function:global:Get-AzContext' -Value { $null }
    $global:SfExternalGuardNames = @($names | Sort-Object -Unique) + 'Get-AzContext'
}

function Unblock-SfExternalCalls {
    <# Remove the functions Block-SfExternalCalls made, and only those. #>
    [CmdletBinding()]
    param()
    # MEASURED: Remove-Item on "function:global:<name>" removes nothing and
    # says nothing. The plain path finds the global function through the scope
    # chain, because this function defines none of these names.
    foreach ($n in @($global:SfExternalGuardNames)) {
        if ($n -and (Test-Path -LiteralPath "function:$n")) { Remove-Item -LiteralPath "function:$n" }
    }
    Remove-Variable -Name SfExternalGuardNames -Scope Global -ErrorAction SilentlyContinue
}
