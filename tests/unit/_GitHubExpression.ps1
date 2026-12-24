# Runs a GitHub Actions expression (the if: of a job) with an event payload,
# so a test RUNS the condition of a workflow and does not match its text
# (SF-STRANGER-RUNS-1). It knows only what the factory's conditions use:
# strings, null, true, false, property access, ==, !=, !, &&, ||, brackets,
# contains, fromJSON and format. Anything else throws, so a condition it
# cannot run never passes a test.
#
# The rules, from GitHub's page
# https://docs.github.com/en/actions/reference/workflows-and-actions/expressions
# (read 2026-12-24 by another session of this work; not opened from this
# container. That session confirmed that == and contains ignore the case; the
# other rules are from a web search extract of the page):
# == ignores the case of strings; two values of different types compare as
# numbers (null is 0, an empty string is 0, any other text is not a number);
# contains looks for an equal item in an array, and for a part of the text in
# a string; a property that is not there is null; && and || give back one of
# their two values.

function Test-SfExpressionEqual {
    param($Left, $Right)
    if ($Left -is [string] -and $Right -is [string]) { return ($Left -ieq $Right) }
    if ($Left -is [System.Collections.ICollection] -or $Right -is [System.Collections.ICollection]) { return [object]::ReferenceEquals($Left, $Right) }
    $number = {
        param($v)
        if ($null -eq $v) { return 0.0 }
        if ($v -is [bool]) { return $(if ($v) { 1.0 } else { 0.0 }) }
        if ($v -is [string]) { if ($v.Trim() -eq '') { return 0.0 }; $n = 0.0; if ([double]::TryParse($v, [ref]$n)) { return $n }; return [double]::NaN }
        [double]$v
    }
    (& $number $Left) -eq (& $number $Right)
}

function Test-SfExpressionTrue {
    param($Value)
    if ($null -eq $Value) { return $false }
    if ($Value -is [System.Collections.ICollection]) { return $true }
    if ($Value -is [string]) { return $Value -cne '' }
    [bool]$Value
}

function Invoke-SfGitHubExpression {
    <# The value of -Text with -Context (github, inputs, ... as hashtables). #>
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][System.Collections.IDictionary]$Context)
    $tokens = [System.Collections.Generic.List[object]]::new()
    $rest = $Text
    while ($rest.Trim()) {
        $rest = $rest.TrimStart()
        if ($rest -cmatch "^'((?:[^']|'')*)'") { $tokens.Add(@{ kind = 'string'; value = $Matches[1].Replace("''", "'") }) }
        elseif ($rest -cmatch '^(&&|\|\||==|!=|!|\(|\)|,)') { $tokens.Add(@{ kind = 'sign'; value = $Matches[1] }) }
        elseif ($rest -cmatch '^([A-Za-z_][A-Za-z0-9_-]*(?:\.[A-Za-z_][A-Za-z0-9_-]*)*)') { $tokens.Add(@{ kind = 'name'; value = $Matches[1] }) }
        else { throw "The expression has text the test cannot run: $rest" }
        $rest = $rest.Substring($Matches[0].Length)
    }
    $tokens.Add(@{ kind = 'end'; value = '' })
    $state = @{ at = 0; tokens = $tokens; context = $Context }
    $value = Read-SfExpressionOr $state
    if ($state.tokens[$state.at].kind -cne 'end') { throw "The expression has text after its end: $($state.tokens[$state.at].value)" }
    # The comma keeps an array one value.
    , $value
}

function Test-SfExpressionSign { param($State, [string]$Sign) $t = $State.tokens[$State.at]; $t.kind -ceq 'sign' -and $t.value -ceq $Sign }

function Read-SfExpressionOr {
    param($State)
    $left = Read-SfExpressionAnd $State
    while (Test-SfExpressionSign $State '||') { $State.at++; $right = Read-SfExpressionAnd $State; if (-not (Test-SfExpressionTrue $left)) { $left = $right } }
    , $left
}

function Read-SfExpressionAnd {
    param($State)
    $left = Read-SfExpressionCompare $State
    while (Test-SfExpressionSign $State '&&') { $State.at++; $right = Read-SfExpressionCompare $State; if (Test-SfExpressionTrue $left) { $left = $right } }
    , $left
}

function Read-SfExpressionCompare {
    param($State)
    $left = Read-SfExpressionUnary $State
    while ((Test-SfExpressionSign $State '==') -or (Test-SfExpressionSign $State '!=')) {
        $sign = $State.tokens[$State.at].value
        $State.at++
        $right = Read-SfExpressionUnary $State
        $equal = Test-SfExpressionEqual $left $right
        $left = if ($sign -ceq '==') { $equal } else { -not $equal }
    }
    , $left
}

function Read-SfExpressionUnary {
    param($State)
    if (Test-SfExpressionSign $State '!') { $State.at++; $v = Read-SfExpressionUnary $State; return (-not (Test-SfExpressionTrue $v)) }
    if (Test-SfExpressionSign $State '(') {
        $State.at++
        $v = Read-SfExpressionOr $State
        if (-not (Test-SfExpressionSign $State ')')) { throw 'The expression has a bracket with no end.' }
        $State.at++
        return , $v
    }
    $token = $State.tokens[$State.at]
    $State.at++
    if ($token.kind -ceq 'string') { return $token.value }
    if ($token.kind -cne 'name') { throw "The expression has '$($token.value)' where a value must be." }
    if (Test-SfExpressionSign $State '(') {
        $State.at++
        $values = [System.Collections.Generic.List[object]]::new()
        while (-not (Test-SfExpressionSign $State ')')) {
            $values.Add((Read-SfExpressionOr $State))
            if (Test-SfExpressionSign $State ',') { $State.at++ } elseif (-not (Test-SfExpressionSign $State ')')) { throw "The call of $($token.value) has no end." }
        }
        $State.at++
        switch ($token.value) {
            'contains' {
                $where = $values[0]; $what = $values[1]
                if ($where -is [System.Collections.IList]) { foreach ($item in $where) { if (Test-SfExpressionEqual $item $what) { return $true } }; return $false }
                return ([string]$where).Contains([string]$what, [System.StringComparison]::OrdinalIgnoreCase)
            }
            'fromJSON' { return , (ConvertFrom-Json -InputObject ([string]$values[0]) -AsHashtable -NoEnumerate) }
            'format' { return ([string]::Format([string]$values[0], $values.GetRange(1, $values.Count - 1).ToArray())) }
            default { throw "The test cannot run the function $($token.value)." }
        }
    }
    switch -CaseSensitive ($token.value) { 'true' { return $true } 'false' { return $false } 'null' { return $null } }
    $parts = $token.value -split '\.'
    if (-not $State.context.Contains($parts[0])) { throw "The test gives no context named $($parts[0])." }
    $v = $State.context
    foreach ($part in $parts) { $v = if ($v -is [System.Collections.IDictionary]) { $v[$part] } else { $null } }
    , $v
}
