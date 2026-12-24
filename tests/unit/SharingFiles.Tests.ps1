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
        # Every line has a check: the first three here, all the others by the hash.
        if ((@($lines | Select-Object -First 3) -join "`n") -cne "MIT License`n`n$script:copyrightLine") {
            'The first three lines are not the title, an empty line and the copyright line that names no person.'
        }
        $body = ($lines | Select-Object -Skip 3) -join "`n"
        $hash = [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($body)))
        if ($hash -ne $script:mitBodyHash) { 'The text after the copyright line is not the MIT text.' }
    }

    function Get-SfContactAddress {
        <#
            Finds these shapes in a text, also in an example: an email
            address, an @ handle, mailto:, a telephone number of nine or more
            characters, and a web address outside docs.github.com. A date such as
            2026-12-24 is not a telephone number. It cannot find a person's name.
        #>
        param([string]$Text)
        foreach ($m in [regex]::Matches($Text, '[A-Za-z0-9._%+-]*@[A-Za-z0-9][A-Za-z0-9.-]*|(?i)\bmailto:')) { $m.Value }
        foreach ($m in [regex]::Matches($Text, '(?i)\bhttps?://(?!docs\.github\.com/)[^\s)]+')) { $m.Value }
        foreach ($m in [regex]::Matches(($Text -replace '\b\d{4}-\d{2}-\d{2}\b', ''), '\+?\(?\d[\d ().-]{7,}\d')) { $m.Value }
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
        @{ What = 'text on the line under the title'; Old = "MIT License`n`n"; New = "MIT License`nA. Person owns this.`n" }
        @{ What = 'text between the copyright line and the licence text'; Old = "contributors`n`n"; New = "contributors`nA. Person`n" }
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
        @(Get-SfContactAddress -Text 'Call +1 (555) 010-0100 now.').Count | Should -Be 1
        @(Get-SfContactAddress -Text 'Use https://example.com/contact for help.') | Should -Be @('https://example.com/contact')
        # A date and a page of GitHub's documentation are not contact addresses.
        @(Get-SfContactAddress -Text 'See https://docs.github.com/en/rest (read 2026-12-24).') | Should -BeNullOrEmpty
        @(Get-SfBrokenLink -Text 'Read [it](no-such-file.md).') | Should -Be @('no-such-file.md')
    }

    It 'the security policy names the private route, the route while it is off, and says to put no secret in an issue' {
        $text = (Read-SfRootFile 'SECURITY.md') -replace '\s+', ' '
        $text | Should -Match '\*\*Report a vulnerability\*\*'
        $text | Should -Match 'If you do not see \*\*Report a vulnerability\*\*'
        $text | Should -Match 'Wait for the owner to give you a private place'
        $text | Should -Match 'Never put a secret in an issue'
    }

    It 'the contributor guide points to <_>' -ForEach @('AGENTS.md', 'CLAUDE.md', 'SECURITY.md', 'LICENSE') {
        Read-SfRootFile 'CONTRIBUTING.md' | Should -Match ([regex]::Escape("]($_)"))
    }
}
