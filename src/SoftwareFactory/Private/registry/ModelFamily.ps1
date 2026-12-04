# The model family of a work type (SF-GAMING-REVIEW-1; design section 7, The
# model family of a work type). Agents of one model family can share a blind
# spot, so the status comment says when the builder of a job and its reviewer
# are of one family. The registry has no field for the family: the rule
# takes it from the model field of the entry, and only when that field names
# models of one maker and nothing that is still to be measured. The product
# field never gives a family: GitHub Copilot is a product that runs models of
# more than one maker (review round 1). The guard never reads it.

function Get-SfModelFamilyName {
    <# The two families the rule knows, in the words the status comment uses. #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Claude = 'Claude'; Gpt = 'GPT' }
}

function Get-SfWorkTypeModelFamily {
    <#
        The model family of one registry entry, from its model field. The
        field is split at each comma and each " and "; every part must be one
        model name as its maker writes it:
        - "Claude <Name> <version>" (Claude Opus 5.5): Claude;
        - "GPT-<version>" with an optional name (GPT-6.1 Sol): GPT.
        All parts of one maker give that family. Anything else is $null (Not
        known): models of two makers, a part that is not a model name ("to
        be measured", "or another model", "No model"), an empty part, no
        entry or no model text. The compare holds the case of each word.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $null }
    $model = $Entry['model']
    if ($model -isnot [string]) { return $null }
    $names = Get-SfModelFamilyName
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($part in ($model -csplit ',| and ')) {
        $name = $part.Trim()
        if ($name -cmatch '^Claude [A-Z][a-z]+ [0-9]+(\.[0-9]+)*$') { $found.Add($names.Claude) }
        elseif ($name -cmatch '^GPT-[0-9]+(\.[0-9]+)*( [A-Z][a-z]+)?$') { $found.Add($names.Gpt) }
        else { return $null }
    }
    $families = @($found | Sort-Object -Unique -CaseSensitive)
    if ($families.Count -ne 1) { return $null }
    $families[0]
}

function Get-SfJobModelFamily {
    <#
        The model families of one job: the builder is the job's own work
        type (its worker:<type> label), the reviewer the work type the
        coordinator starts for the review (Get-SfStartWorkType, the first
        usable entry with the role reviewer). Each is $null when it is not
        known: no registry the reader accepted, no such entry, or a model
        field the rule cannot read. The key order is fixed, so two runs give the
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
    $notKnown = 'Not known: whether the builder and the reviewer are of one model family.'
    if ($Families -isnot [System.Collections.IDictionary]) { return $notKnown }
    $names = Get-SfModelFamilyName
    $known = @($names.Claude, $names.Gpt)
    $builder = $Families['builder']
    $reviewer = $Families['reviewer']
    if ($builder -isnot [string] -or $reviewer -isnot [string] -or $known -cnotcontains $builder -or $known -cnotcontains $reviewer) { return $notKnown }
    if ($builder -ceq $reviewer) { return "The builder and the reviewer are of one model family: $builder." }
    $null
}
