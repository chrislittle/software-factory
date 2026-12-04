# The switch of the gaming check (SF-GAMING-REVIEW-1; design section 5, The
# gaming answer, The switch). One rule for the whole factory, from the
# settings file alone: the guard, the readiness check and the merge command
# ask this one function.

function Test-SfGamingCheckOn {
    <#
        True only when the settings file has gamingCheck true, in settings
        that Read-SfTargetSettings read. The reader gives gamingCheck false
        for a file with no field (its default), and for a file of version 2
        or 3, which cannot have the field. A value that is not a boolean was
        refused by the reader, so it never reads as off here.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings)
    $field = $Settings.PSObject.Properties['gamingCheck']
    ($null -ne $field) -and ($field.Value -is [bool]) -and $field.Value
}
