#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-SHARING-FILES-1: the licence, the security policy and the contributor
# guide. No gate can see a person's name (CLAUDE.md hard rule 11), so the
# copyright line is held to its one exact text here. The rest of the licence
# is held to the standard MIT text by its hash, so an edit of one word fails.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:copyrightLine = 'Copyright (c) 2026 the Software Factory contributors'
    # SHA256 of the MIT text after the copyright line, with LF line ends: the
    # file _licenses/mit.txt of github/choosealicense.com, read 2026-12-24.
    $script:mitBodyHash = '21a76c19ae398e37fc00bca26e6850feee362e8188f8507ad44a53475ee62c33'

    function Read-SfRootFile {
        param([string]$Name)
        $file = Join-Path $script:repoRoot $Name
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return '' }
        [System.IO.File]::ReadAllText($file) -replace "`r`n", "`n"
    }

    function Get-SfLicenceProblem {
        <# What makes a licence text something other than the MIT text with the one copyright line. #>
        param([string]$Text)
        $lines = $Text -split "`n"
        if ($lines[0] -cne 'MIT License') { 'The first line is not "MIT License".' }
        $copyright = @($lines | Where-Object { $_ -match '^\s*Copyright\b' })
        if ($copyright.Count -ne 1 -or $copyright[0] -cne $script:copyrightLine) { 'The copyright line is not the one line that names no person.' }
        $body = ($lines | Select-Object -Skip 3) -join "`n"
        $hash = [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($body)))
        if ($hash -ne $script:mitBodyHash) { 'The text after the copyright line is not the MIT text.' }
    }

    function Get-SfContactAddress {
        <# Each email address and each GitHub handle in a text: these files hold no contact address of any kind, also not an example one. #>
        param([string]$Text)
        foreach ($m in [regex]::Matches($Text, '[A-Za-z0-9._%+-]*@[A-Za-z0-9][A-Za-z0-9.-]*|(?i)\bmailto:')) { $m.Value }
    }

    function Get-SfBrokenLink {
        <# Each relative link target that names no file or folder of the repository. #>
        param([string]$Text)
        foreach ($m in [regex]::Matches($Text, '\]\(([^)\s]+)\)')) {
            $target = $m.Groups[1].Value
            if ($target -match '^(?:[a-z]+:|#)') { continue }
            if (-not (Test-Path -LiteralPath (Join-Path $script:repoRoot ($target -split '#')[0]))) { $target }
        }
    }

    $script:licence = Read-SfRootFile 'LICENSE'
}

Describe 'the licence' {

    It 'is the MIT text, and its copyright line names no person' {
        $script:licence | Should -Not -BeNullOrEmpty
        @(Get-SfLicenceProblem -Text $script:licence) | Should -BeNullOrEmpty
    }

    It 'the check finds a planted problem: <What>' -ForEach @(
        @{ What = 'a person in the copyright line'; Old = 'the Software Factory contributors'; New = 'A. Person' }
        @{ What = 'a second copyright line'; Old = "contributors`n"; New = "contributors`nCopyright (c) 2026 A. Person`n" }
        @{ What = 'one changed word'; Old = 'free of charge'; New = 'for a charge' }
        @{ What = 'another title'; Old = 'MIT License'; New = 'A License' }
    ) {
        $planted = $script:licence.Replace($Old, $New)
        $planted | Should -Not -BeExactly $script:licence
        @(Get-SfLicenceProblem -Text $planted).Count | Should -BeGreaterThan 0
    }

    It 'the README names the MIT licence and links the file' {
        $section = [regex]::Match((Read-SfRootFile 'README.md'), '(?ms)^## Licence\n(.*?)(?=^## |\z)').Groups[1].Value
        $section | Should -Match '\[MIT licence\]\(LICENSE\)'
    }
}

Describe 'the security policy and the contributor guide' {

    It '<_> exists, each link names a file, and it holds no contact address' -ForEach @('SECURITY.md', 'CONTRIBUTING.md') {
        $text = Read-SfRootFile $_
        $text | Should -Not -BeNullOrEmpty
        @(Get-SfBrokenLink -Text $text) | Should -BeNullOrEmpty
        @(Get-SfContactAddress -Text $text) | Should -BeNullOrEmpty
        Read-SfRootFile 'README.md' | Should -Match ([regex]::Escape("]($_)"))
    }

    It 'the checks find a planted address and a planted broken link' {
        @(Get-SfContactAddress -Text ('Write to security@' + 'example.com.')).Count | Should -Be 1
        @(Get-SfContactAddress -Text 'Ask @octocat for help.').Count | Should -Be 1
        @(Get-SfBrokenLink -Text 'Read [it](no-such-file.md).') | Should -Be @('no-such-file.md')
    }

    It 'the security policy names the private route, the route while it is off, and says to put no secret in an issue' {
        $text = (Read-SfRootFile 'SECURITY.md') -replace '\s+', ' '
        $text | Should -Match '\*\*Report a vulnerability\*\*'
        $text | Should -Match 'If you do not see \*\*Report a vulnerability\*\*'
        $text | Should -Match 'Never put a secret in an issue'
    }

    It 'the contributor guide points to <_>' -ForEach @('AGENTS.md', 'CLAUDE.md', 'SECURITY.md', 'LICENSE') {
        Read-SfRootFile 'CONTRIBUTING.md' | Should -Match ([regex]::Escape("]($_)"))
    }
}
