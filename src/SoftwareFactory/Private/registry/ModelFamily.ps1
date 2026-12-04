# The model family of a work type (SF-GAMING-REVIEW-1; design section 7, The
# model family of a work type). Agents of one model family can share a blind
# spot, so the status comment says when the builder of a job and its reviewer
# are of one family. The registry has no field for the family: the rule
# takes it from the product field of the entry. The guard never reads it.

function Get-SfModelFamilyName {
    <# The two families the rule knows, in the words the status comment uses. #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Claude = 'Claude'; Copilot = 'GitHub Copilot' }
}

function Get-SfWorkTypeModelFamily {
    <#
        The model family of one registry entry, from its product field:
        - a product that names Claude and not Copilot: Claude;
        - a product that names Copilot and not Claude: GitHub Copilot;
        - both, neither, no entry or no product text: $null (Not known).
        The compare holds the case of each word: "claude" is not the name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $null }
    $product = $Entry['product']
    if ($product -isnot [string]) { return $null }
    $names = Get-SfModelFamilyName
    $claude = $product.Contains('Claude', [System.StringComparison]::Ordinal)
    $copilot = $product.Contains('Copilot', [System.StringComparison]::Ordinal)
    if ($claude -and -not $copilot) { return $names.Claude }
    if ($copilot -and -not $claude) { return $names.Copilot }
    $null
}

function Get-SfJobModelFamily {
    <#
        The model families of one job: the builder is the job's own work
        type (its worker:<type> label), the reviewer the work type the
        coordinator starts for the review (Get-SfStartWorkType, the first
        usable entry with the role reviewer). Each is $null when it is not
        known: no registry the reader accepted, no such entry, or a product
        the rule cannot read. The key order is fixed, so two runs give the
        same document.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$JobWorkType
    )
    $builder = $null
    if ($JobWorkType) { $builder = Get-SfWorkTypeModelFamily -Entry (Get-SfStartWorkType -Registry $Registry -Kind builder -JobWorkType $JobWorkType) }
    $reviewer = Get-SfWorkTypeModelFamily -Entry (Get-SfStartWorkType -Registry $Registry -Kind reviewer -JobWorkType $JobWorkType)
    [ordered]@{ builder = $builder; reviewer = $reviewer }
}

function Get-SfModelFamilySentence {
    <#
        The sentence the status comment adds at Review and at CI, or $null:
        - both families known and the same: "The builder and the reviewer
          are of one model family: <family>.";
        - two known families that differ: $null, nothing is added;
        - anything else (a family that is $null, a word outside the two, a
          value that is not a document): the Not known sentence.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Families)
    $notKnown = 'Model family: Not known. The registry does not show the model family of the builder or the reviewer.'
    if ($Families -isnot [System.Collections.IDictionary]) { return $notKnown }
    $names = Get-SfModelFamilyName
    $known = @($names.Claude, $names.Copilot)
    $builder = $Families['builder']
    $reviewer = $Families['reviewer']
    if ($builder -isnot [string] -or $reviewer -isnot [string] -or $known -cnotcontains $builder -or $known -cnotcontains $reviewer) { return $notKnown }
    if ($builder -ceq $reviewer) { return "The builder and the reviewer are of one model family: $builder." }
    $null
}
