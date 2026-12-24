# The one rule for a risk label of a job ticket (design section 4, The job
# facts; SF-RISK-LABEL-CASE-1). Before this item each reader compared the
# name with its case, so a job with Risk:risky got no security pass.

function Test-SfRiskLabel {
    <#
        Whether one of the labels is a risk label: its name starts with
        risk:, with case ignored. A risk label can only raise the risk, so
        every reader reads it in any case. The coordinator still writes the
        exact name risk:risky.

        The compare is ordinal. -ilike follows the language settings of the
        PC: with tr-TR it does not find RISK: (measured 2026-12-24).
        tests/fixtures/risk-labels.json holds this rule and the app's
        isRiskLabel to one list.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels)
    [bool]@($Labels | Where-Object { $_ -is [string] -and $_.StartsWith('risk:', [System.StringComparison]::OrdinalIgnoreCase) }).Count
}
