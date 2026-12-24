#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# CLAUDE.md hard rule 11: NOBODY REAL IS NAMED IN THIS REPOSITORY.
#
# In an earlier project a real subscription id sat in 14 tracked files, a
# personal email address sat in a test written hours earlier as sample data for
# an audit record, and an employer's tenant name sat in seven files. None of it
# was a credential. All of it turns "here is our tool" into "here is who runs it
# and where".
#
# EVERY RULE HERE IS INVERTED. A check that listed the ids or addresses to ban
# would have to contain them. So every id must be a known placeholder, every
# email must be at a documentation domain, and every GitHub account named in a
# URL must be on a short list - and anything else fails, including an id nobody
# has written yet.
#
# WHAT THIS CANNOT CATCH: a person's name, or a tenant's name, has no shape.
# There is no check for those; there is the hard rule, and review.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    # Tracked files and new files not yet committed, so a branch is checked
    # before its first commit.
    $script:files = @(
        & git -C $script:repoRoot ls-files --cached --others --exclude-standard |
            Where-Object { Test-Path -LiteralPath (Join-Path $script:repoRoot $_) -PathType Leaf } |
            ForEach-Object { [pscustomobject]@{ Rel = $_; Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $_)) } }
    )

    function Find-SfOffender {
        param([string]$Pattern, [scriptblock]$IsAllowed, [string]$Group = '0', [object[]]$Files = $script:files)
        foreach ($f in $Files) {
            foreach ($m in [regex]::Matches($f.Text, $Pattern)) {
                $value = $m.Groups[$Group].Value
                if (-not (& $IsAllowed $value $f.Rel)) { "$($f.Rel) : $value" }
            }
        }
    }

    $script:guidPattern = '(?i)\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b'
    # The only ids allowed anywhere: obvious placeholders in Microsoft's
    # documentation style, never a real tenant, subscription, App or
    # installation.
    $script:allowedIds = @(
        '00000000-0000-0000-0000-000000000000'
        '11111111-2222-3333-4444-555555555555'
        'aaaa0a0a-bb1b-cc2c-dd3d-eeeeee4e4e4e'
    )
    # The one id that is not a placeholder (SF-MODULE-PACKAGE-1): the module's
    # own id, a random value that the PowerShell Gallery needs. It names no
    # person, tenant or App. It is allowed in the module manifest only, so it
    # is written here in two parts.
    $script:moduleIdFile = 'src/SoftwareFactory/SoftwareFactory.psd1'
    $script:moduleId = '11361541-c575' + '-43e4-a35b-6fc7d1cd7fbd'
    function Find-SfIdOffender {
        param([object[]]$Files = $script:files)
        Find-SfOffender -Files $Files -Pattern $script:guidPattern -IsAllowed {
            param($v, $rel)
            $script:allowedIds -contains $v.ToLowerInvariant() -or ($rel -ceq $script:moduleIdFile -and $v -ceq $script:moduleId)
        }
    }

    # RFC 2606 reserves example.* and .invalid; contoso is Microsoft's own
    # documentation company.
    $script:docDomains = @('example.com', 'example.org', 'example.net', 'contoso.com', 'localhost', 'invalid', 'test')
    $script:emailPattern = '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'

    # GitHub accounts a URL or an action reference may name: documentation
    # placeholders, and the publishers of the actions and tools this
    # repository cites. The repository owner's own handle is not here: it
    # belongs in the git remote, never in a file. powershell publishes the
    # PowerShell release the coordinator routine installs (SF-COORDINATOR-1).
    $script:allowedAccounts = @('contoso', 'example', 'octo-org', 'actions', 'github', 'anthropics', 'microsoft', 'azure', 'powershell')
    # GitHub's own top-level pages, which are not accounts.
    $script:githubPages = @('orgs', 'settings', 'apps', 'features', 'marketplace', 'login', 'enterprise', 'copilot',
                            'pricing', 'topics', 'search', 'notifications', 'new', 'about', 'security', 'repos', 'users')
    # Every form an account takes: a profile URL with or without a trailing
    # slash, the SSH remote form, raw and api URLs, and
    # ghcr.io images. The SF-SCAFFOLD-1 review found the first version read
    # only the form with a trailing slash after the account, and missed the rest.
    $script:githubPattern = '(?i)(?:(?<![a-z0-9.-])(?:www\.)?github\.com[/:]|raw\.githubusercontent\.com/|api\.github\.com/(?:repos|users|orgs)/|\bghcr\.io/)(?<owner>[a-z0-9][a-z0-9-]*)'
    $script:githubPagesPattern = '(?i)\b(?<owner>[a-z0-9][a-z0-9-]*)\.github\.io\b'
    $script:usesPattern = '(?im)^\s*-?\s*uses:\s*(?<owner>[a-z0-9][a-z0-9-]*)/'

    # Azure host names that name one real resource, and the tenant's own
    # domain.
    $script:azureHostPattern = '(?i)\b(?<name>[a-z0-9][a-z0-9-]*)\.(?:vault\.azure\.net|azurewebsites\.net|azurestaticapps\.net|azurecr\.io|onmicrosoft\.com|servicebus\.windows\.net|database\.windows\.net|documents\.azure\.com|(?:blob|queue|table|file|dfs)\.core\.windows\.net)\b'
}

Describe 'no live identifiers: the scan reads something' {

    It 'finds files to check, so this cannot pass by scanning nothing' {
        $script:files.Count | Should -BeGreaterThan 30
    }

    It 'each pattern finds a planted example, or every check below is empty' {
        ('somebody@' + 'a-real-company.co.uk') | Should -Match $script:emailPattern
        # Each example is joined from two parts, so this file does not hold it.
        ('12345678-90ab' + '-cdef-1234-567890abcdef') | Should -Match $script:guidPattern
        ('https://github.com/' + 'someone-real/repo') | Should -Match $script:githubPattern
        ('    - uses: ' + 'someone-real/action@abc') | Should -Match $script:usesPattern
        ('https://prod-kv.vault' + '.azure.net') | Should -Match $script:azureHostPattern
    }

    It 'leaves alone a GitHub subdomain that names no account: <_>' -ForEach @(
        'https://docs.github.com/en/rest', 'https://api.github.com/app/installations', 'https://api.github.com/graphql', 'https://gist.github.com/'
    ) {
        # A dot is a word boundary, so a pattern that starts with \b before the
        # domain also read docs.github.com/en as the account en (re-review of
        # SF-SCAFFOLD-1).
        [regex]::Match($_, $script:githubPattern).Success | Should -BeFalse
    }

    It 'finds the account in each form it takes: <Form>' -ForEach @(
        @{ Form = 'profile, no slash'; Text = ('https://github.com/' + 'someone-real');              Rx = 'githubPattern'; Want = 'someone-real' }
        @{ Form = 'www form';          Text = ('https://www.github.com/' + 'someone-real');          Rx = 'githubPattern'; Want = 'someone-real' }
        @{ Form = 'SSH remote';        Text = ('git@' + 'github.com:' + 'someone-real/repo.git');          Rx = 'githubPattern'; Want = 'someone-real' }
        @{ Form = 'ghcr.io image';     Text = ('ghcr.io/' + 'someone-real/image:1');                  Rx = 'githubPattern'; Want = 'someone-real' }
        @{ Form = 'api users';         Text = ('https://api.github.com/users/' + 'someone-real');     Rx = 'githubPattern'; Want = 'someone-real' }
        @{ Form = 'github.io';         Text = ('someone-real' + '.github.io');                        Rx = 'githubPagesPattern'; Want = 'someone-real' }
        @{ Form = 'tenant domain';     Text = ('fabrikam' + '.onmicrosoft.com');                       Rx = 'azureHostPattern'; Want = 'fabrikam' }
        @{ Form = 'registry';          Text = ('prodreg' + '.azurecr.io');                             Rx = 'azureHostPattern'; Want = 'prodreg' }
        @{ Form = 'queue';             Text = ('prodstore' + '.queue.core.windows.net');               Rx = 'azureHostPattern'; Want = 'prodstore' }
        @{ Form = 'static app';        Text = ('prod-site' + '.azurestaticapps.net');                  Rx = 'azureHostPattern'; Want = 'prod-site' }
    ) {
        $rx = Get-Variable -Scope Script -Name $Rx -ValueOnly
        $m = [regex]::Match($Text, $rx)
        $m.Success | Should -BeTrue
        $value = if ($m.Groups['owner'].Success) { $m.Groups['owner'].Value } else { $m.Groups['name'].Value }
        $value | Should -Be $Want
    }
}

Describe 'no live identifiers: the repository' {

    It 'every id is a known placeholder' {
        $found = @(Find-SfIdOffender)
        $found -join '; ' | Should -BeNullOrEmpty -Because 'a real tenant, subscription, App or installation id names where the factory runs'
    }

    It 'the module manifest has the one allowed module id' {
        (Import-PowerShellDataFile -LiteralPath (Join-Path $script:repoRoot $script:moduleIdFile))['GUID'] | Should -BeExactly $script:moduleId
    }

    It 'the module id is allowed in the manifest only: <Case>' -ForEach @(
        @{ Case = 'the id in the manifest'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; Id = 'module'; Bad = 0 }
        @{ Case = 'a second id in the manifest'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; Id = 'module and other'; Bad = 1 }
        @{ Case = 'another id in the manifest'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; Id = 'other'; Bad = 1 }
        @{ Case = 'the module id in another file'; File = 'docs/design.md'; Id = 'module'; Bad = 1 }
        @{ Case = 'the module id in another manifest of that name'; File = 'x/src/SoftwareFactory/SoftwareFactory.psd1'; Id = 'module'; Bad = 1 }
        @{ Case = 'another id in another file'; File = 'docs/design.md'; Id = 'other'; Bad = 1 }
    ) {
        $other = '12345678-90ab' + '-cdef-1234-567890abcdef'
        $text = switch ($Id) { 'module' { $script:moduleId } 'other' { $other } default { "$($script:moduleId) $other" } }
        @(Find-SfIdOffender -Files @([pscustomobject]@{ Rel = $File; Text = "GUID = '$text'" })).Count | Should -Be $Bad
    }

    It 'every email address is at a documentation domain' {
        $found = @(Find-SfOffender -Pattern $script:emailPattern -IsAllowed {
                param($v)
                $domain = ($v -split '@')[1].TrimEnd('.').ToLowerInvariant()
                [bool]($script:docDomains | Where-Object { $domain -eq $_ -or $domain.EndsWith(".$_") })
            })
        $found -join '; ' | Should -BeNullOrEmpty -Because 'a real address names a real person; use example.com'
    }

    It 'every GitHub account in a URL is a placeholder or a publisher this repository cites' {
        $found = @(Find-SfOffender -Pattern $script:githubPattern -Group 'owner' -IsAllowed {
                param($v) ($script:allowedAccounts + $script:githubPages) -contains $v.ToLowerInvariant() })
        $found += @(Find-SfOffender -Pattern $script:githubPagesPattern -Group 'owner' -IsAllowed { param($v) $script:allowedAccounts -contains $v.ToLowerInvariant() })
        $found -join '; ' | Should -BeNullOrEmpty -Because 'a GitHub handle names a person; write <owner> or contoso'
    }

    It 'every action a workflow uses comes from an account on the list' {
        $found = @(Find-SfOffender -Pattern $script:usesPattern -Group 'owner' -IsAllowed { param($v) $script:allowedAccounts -contains $v.ToLowerInvariant() })
        $found -join '; ' | Should -BeNullOrEmpty -Because 'a new action publisher is a decision: add it to the list with a reason'
    }

    It 'no Azure host name names a real resource' {
        $found = @(Find-SfOffender -Pattern $script:azureHostPattern -Group 'name' -IsAllowed { param($v) $v -match '^(contoso|example)' })
        $found -join '; ' | Should -BeNullOrEmpty -Because 'a Key Vault or App name says where the factory keeps its keys'
    }
}
