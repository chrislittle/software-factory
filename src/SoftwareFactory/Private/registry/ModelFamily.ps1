# The model family of a work type (SF-GAMING-REVIEW-1; design section 7, The
# model family of a work type). Agents of one model family can share a blind
# spot, so the status comment says when the builder of a job and its reviewer
# are of one family. The registry has no field for the family: the rule
# takes it from the model field of the entry, and only when that field names
# models of one maker and nothing that is still to be measured. The product
# field never gives a family: GitHub Copilot is a product that runs models of
# more than one maker (review round 1). The guard never reads it.

function Get-SfModelFamilyName {
    <#
        The families the rule knows, in the words the status comment uses.
        This is the one list: the sentence reads its known words from here
        (SF-MODEL-FAMILY-GEMINI-1 added Gemini).
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Claude = 'Claude'; Gpt = 'GPT'; Gemini = 'Gemini' }
}

function Get-SfWorkTypeModelFamily {
    <#
        The model family of one registry entry, from its model field. The
        field is split at each comma and each " and "; every part must be one
        model name as its maker writes it, or one model id as a tool takes
        it:
        - "Claude <Name> <version>" (Claude Opus 5.6): Claude;
        - "Newest Claude <Name>" (Newest Claude Opus): Claude. A Claude cloud
          work type asks for the newest version of one family so
          (SF-MODEL-NEWEST-1);
        - a Claude id as Anthropic writes it, claude-<name>-<major>, then
          -<minor> and a date of 8 digits if there are (claude-opus-5-6,
          claude-haiku-4-5-20251001): Claude. The form is on
          https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md,
          read 2026-12-31;
        - "GPT-<version>" with an optional name (GPT-6.1 Sol): GPT;
        - "Gemini <version> <Name>", with one or more names, each of which
          can join two words with a dash (Gemini 4 Carbon, Gemini 2.5
          Flash-Lite): Gemini (SF-MODEL-FAMILY-GEMINI-1);
        - an id in lower case: the maker (claude, gpt or gemini), then
          parts joined by dashes. One part is the version: digits, with
          dots between them. Every other part is lower-case letters only,
          and is never a maker's name or "or" or "and", so an id cannot
          name two makers (claude-opus-4.6, gpt-5.4, gemini-4-carbon): the
          maker's family (SF-MODEL-FAMILY-GEMINI-1; the forms are in its
          item file, with the pages and the date they were read). The
          words of a Gemini name follow the same rule.
        All parts of one maker give that family. Anything else is $null (Not
        known): models of two makers, a part that is not a model name ("to
        be measured", "or another model", "No model"), a maker with no
        version ("Gemini", "gpt"), an empty part, no entry or no model text.
        The compare holds the case of each word.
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
        elseif ($name -cmatch '\ANewest Claude (?!(Claude|Gpt|Gemini|Or|And)\z)[A-Z][a-z]+\z') { $found.Add($names.Claude) }
        elseif ($name -cmatch '\Aclaude-(?!(claude|gpt|gemini|or|and)-)[a-z]+-[0-9]{1,2}(-[0-9]{1,2}(-[0-9]{8})?)?\z') { $found.Add($names.Claude) }
        elseif ($name -cmatch '^GPT-[0-9]+(\.[0-9]+)*( [A-Z][a-z]+)?$') { $found.Add($names.Gpt) }
        # A word after the maker is never a maker's name or a joining word,
        # so one name or id cannot name two makers (review of
        # SF-MODEL-FAMILY-GEMINI-1).
        elseif ($name -cmatch '^Gemini [0-9]+(\.[0-9]+)*( (?!(Claude|Gpt|Gemini|Or|And)\b)[A-Z][a-z]+(-[A-Z][a-z]+)?)+$') { $found.Add($names.Gemini) }
        elseif ($name -cmatch '^(?<maker>claude|gpt|gemini)(-(?!(claude|gpt|gemini|or|and)(-|$))[a-z]+)*-[0-9]+(\.[0-9]+)*(-(?!(claude|gpt|gemini|or|and)(-|$))[a-z]+)*$') {
            switch -CaseSensitive ($Matches['maker']) {
                'claude' { $found.Add($names.Claude) }
                'gpt' { $found.Add($names.Gpt) }
                'gemini' { $found.Add($names.Gemini) }
            }
        }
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
        - anything else (a family that is $null, a word outside the families
          of Get-SfModelFamilyName, a value that is not a document): the
          Not known sentence.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Families)
    $notKnown = 'Not known: whether the builder and the reviewer are of one model family.'
    if ($Families -isnot [System.Collections.IDictionary]) { return $notKnown }
    # SF-MODEL-FAMILY-GEMINI-1: every family the rule can give, from the one
    # list, so a new family is never read as Not known here.
    $known = @((Get-SfModelFamilyName).PSObject.Properties.Value)
    $builder = $Families['builder']
    $reviewer = $Families['reviewer']
    if ($builder -isnot [string] -or $reviewer -isnot [string] -or $known -cnotcontains $builder -or $known -cnotcontains $reviewer) { return $notKnown }
    if ($builder -ceq $reviewer) { return "The builder and the reviewer are of one model family: $builder." }
    $null
}

function Get-SfReasonWithoutModelFamily {
    <#
        A reason that was read back from a status comment, without the
        sentence of Get-SfModelFamilySentence at its end. The writer
        (Build-SfNextStepResult) adds that sentence to each reason at Review
        and at CI, so a stored reason that is written again would hold it one
        time more on each pass (SF-OWNER-LABEL-RULE-1, review round 1). Every
        sentence the function can give is removed: the registry can change
        between two passes.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Reason)
    $sentences = @(Get-SfModelFamilySentence -Families $null)
    foreach ($family in @((Get-SfModelFamilyName).PSObject.Properties.Value)) {
        $sentences += Get-SfModelFamilySentence -Families @{ builder = $family; reviewer = $family }
    }
    foreach ($sentence in $sentences) {
        if ($Reason.EndsWith(" $sentence", [System.StringComparison]::Ordinal)) { return $Reason.Substring(0, $Reason.Length - $sentence.Length - 1) }
    }
    $Reason
}
