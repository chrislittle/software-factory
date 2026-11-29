#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Get-SfCodeOnly is what every "this code no longer calls X" check reads, so a
# check is only as good as the removal. These are the cases that broke the
# helper's first versions in the target repository.
BeforeAll {
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
}

Describe 'Get-SfCodeOnly: PowerShell' {

    It 'removes a trailing comment on a line of code' {
        $out = Get-SfCodeOnly -Text '$merged = $null # gh pr merge' -Language PowerShell
        $out | Should -Not -Match 'gh pr merge'
        $out | Should -Match '\$merged = \$null'
    }

    It 'keeps a hash inside a string' {
        Get-SfCodeOnly -Text "`$label = 'factory:#ready'" -Language PowerShell | Should -Match 'factory:#ready'
    }

    It 'removes a block comment' {
        Get-SfCodeOnly -Text "<# gh api #>`n`$x = 1" -Language PowerShell | Should -Not -Match 'gh api'
    }
}

Describe 'Get-SfCodeOnly: JavaScript and pages' {

    It 'removes a line comment and keeps a // inside a string' {
        $out = Get-SfCodeOnly -Text "const u = 'https://api.github.com'; // fetch(u)" -Language CStyle
        $out | Should -Match 'https://api\.github\.com'
        $out | Should -Not -Match 'fetch'
    }

    It 'is not confused by a regex that holds a quote' {
        $js = "const esc = (v) => String(v).replace(/[&<>`"']/g, '');`n// fetch(gone)`nconst kept = 1;"
        $out = Get-SfCodeOnly -Text $js -Language CStyle
        $out | Should -Not -Match 'fetch'
        $out | Should -Match 'const kept = 1'
    }

    It 'removes an HTML comment in a page' {
        Get-SfCodeOnly -Text "<!-- the viewer's fetch( -->`n<p>x</p>" -Language CStyle | Should -Not -Match 'fetch'
    }

    It 'removes a comment inside a template literal interpolation' {
        $out = Get-SfCodeOnly -Text 'const s = `a ${ b /* fetch( */ } c`;' -Language CStyle
        $out | Should -Not -Match 'fetch'
        $out | Should -Match 'a \$\{ b'
    }
}

Describe 'Get-SfCodeOnly: shell' {

    It 'removes a comment at the start of a word and keeps a hash inside a word' {
        $out = Get-SfCodeOnly -Text "echo a#b # gh pr merge" -Language Shell
        $out | Should -Match 'a#b'
        $out | Should -Not -Match 'gh pr merge'
    }
}
