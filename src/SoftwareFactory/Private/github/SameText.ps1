# The factory's one exact comparison of a text from outside (SF-CI-RESULT-STEP-1;
# design section 5, Merging). -ceq compares by culture rules, and those ignore
# some characters that nobody sees: it says that ci.yml with U+200B in it is
# ci.yml. A hashtable literal (@{}) ignores case, so it is no table for a path:
# keep a list, and find the entry with Test-SfSameText.
#
# The compares that still use -ceq are listed in SF-ORDINAL-COMPARE-2.
# Pure: no call leaves the process (CLAUDE.md hard rule 2).

function Test-SfSameText {
    <# True when the value is this text, character by character (ordinal). #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    ($Value -is [string]) -and $Value.Length -eq $Text.Length -and $Value.IndexOf($Text, [System.StringComparison]::Ordinal) -eq 0
}
