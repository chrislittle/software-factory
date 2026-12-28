# Two pure checks on the work-type registry (SF-REGISTRY-1).
#
# Test-SfRegistryRoles: the bootstrap's check (design section 13, step 3).
# Every role must have at least one choice that is on: the coordinator, a
# builder, a reviewer and the release security scan. A "to prove" choice
# counts only when the owner set it on knowingly, and the check then says
# that it is unproven. A missing decider, security reviewer or layer-2 scan
# does not stop the bootstrap: each job that needs one waits for the owner
# (design section 3a; the decider since SF-WORKTYPE-STARTER-SET-1).
#
# Compare-SfWorkTypeRegistry: what a change to the registry does to running
# jobs (design section 7). A type turned off, or taken out, gets no new job,
# and its running jobs finish. Nothing here stops a job.

function Get-SfRegistryRole {
    <# The roles in the order the check names them, with the words the owner reads. #>
    [CmdletBinding()]
    param()
    @(
        [pscustomobject]@{ Role = 'coordinator'; Words = 'the coordinator'; Required = $true }
        # The decider waits, and does not stop the install
        # (SF-WORKTYPE-STARTER-SET-1): the decider workflow of the starter
        # set is not proven, so it gets no work until the owner accepts it
        # (SF-DECIDER-WORKFLOW-1), and the coordinator counts no answer from
        # any other place. So each new job, also with all its
        # job facts on labels (SF-INTAKE-READY-1), waits for the owner, as the decider line of Your actions says.
        # Design section 3a: only an answer of the decider workflow counts, so
        # the reason names that one place (Place) and no other decider.
        [pscustomobject]@{ Role = 'decider'; Words = 'the decider'; Required = $false; Place = 'decider-workflow' }
        [pscustomobject]@{ Role = 'builder'; Words = 'a builder'; Required = $true }
        [pscustomobject]@{ Role = 'reviewer'; Words = 'a reviewer'; Required = $true }
        [pscustomobject]@{ Role = 'release-security-scan'; Words = 'the release security scan'; Required = $true }
        [pscustomobject]@{ Role = 'security-reviewer'; Words = 'the security reviewer'; Required = $false }
        [pscustomobject]@{ Role = 'layer-2-scan'; Words = 'the layer-2 scan'; Required = $false }
    )
}

function Test-SfRegistryRoles {
    <#
    .SYNOPSIS
        Says whether every role has a choice that is on.
    .DESCRIPTION
        Returns Complete (no required role is missing), MissingRoles (required
        roles with no usable choice: the bootstrap stops and names them),
        WaitingRoles (the decider, the security reviewer or the layer-2 scan
        with no usable choice: jobs that need one wait for the owner), UnprovenRoles (roles
        filled only by a "to prove" choice the owner set on knowingly), and
        Reasons (one plain sentence group for each).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Registry)

    # A registry that did not come through its reader is not read: an empty
    # one would name every role as missing, an answer nothing measured.
    if (-not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        throw 'Not known: the work-type registry did not come through its reader. The role check did not run.'
    }

    $entries = @($Registry['workTypes'])
    $missing = [System.Collections.Generic.List[string]]::new()
    $waiting = [System.Collections.Generic.List[string]]::new()
    $unproven = [System.Collections.Generic.List[string]]::new()
    $reasons = [System.Collections.Generic.List[string]]::new()

    foreach ($roleInfo in Get-SfRegistryRole) {
        $choices = @($entries | Where-Object { @($_['roles']) -contains $roleInfo.Role })
        $usable = @($choices | Where-Object { Test-SfWorkTypeUsable -Entry $_ })
        if (-not $usable.Count) {
            $tools = if ($choices.Count) { ' The tools that can fill it: ' + (Join-SfWorkTypeName -Entries $choices -Word 'and') + '.' } else { ' No entry in the registry fills it.' }
            # A not-built choice can never be on, so the owner learns that
            # accepting it does not help (SF-INSTALL-NOVICE-1).
            $notBuilt = @($choices | Where-Object { $_['proof'] -eq 'not-built' })
            $place = @(if ($roleInfo.PSObject.Properties['Place']) { $choices | Where-Object { $_['key'] -ceq $roleInfo.Place } })
            if ($place.Count) {
                $placeName = [string]$place[0]['name']
                # Three true reasons: a choice that is on, and that the owner
                # did not accept, is not "off" (SF-DECIDER-WORKFLOW-1).
                $state = if ($place[0]['proof'] -eq 'not-built') { 'is not built yet.' }
                elseif ($place[0]['on'] -eq $true) { 'is set on in the registry, but it is not proven. It does not count as on until the owner accepts it.' }
                else { 'is off.' }
                $tools = " Only an answer of the $placeName counts. The $placeName $state"
            }
            elseif ($notBuilt.Count) {
                $verb = if ($notBuilt.Count -eq 1) { 'is' } else { 'are' }
                $first = Join-SfWorkTypeName -Entries $notBuilt -Word 'and' -Article
                $tools += ' ' + $first.Substring(0, 1).ToUpperInvariant() + $first.Substring(1) + " $verb not built. No owner can accept it."
            }
            if ($roleInfo.Required) {
                $missing.Add($roleInfo.Role)
                $reasons.Add("No choice is on for $($roleInfo.Words).$tools")
            }
            else {
                $waiting.Add($roleInfo.Role)
                $reasons.Add("No choice is on for $($roleInfo.Words). Each job that needs it waits for the owner.$tools")
            }
            continue
        }
        if (-not @($usable | Where-Object { $_['proof'] -eq 'proven' }).Count) {
            $unproven.Add($roleInfo.Role)
            $reasons.Add("The owner set a choice on for $($roleInfo.Words) that is not proven: $(Join-SfWorkTypeName -Entries $usable -Word 'and').")
        }
    }

    [pscustomobject]@{
        Complete      = ($missing.Count -eq 0)
        MissingRoles  = $missing.ToArray()
        WaitingRoles  = $waiting.ToArray()
        UnprovenRoles = $unproven.ToArray()
        Reasons       = $reasons.ToArray()
    }
}

function Compare-SfWorkTypeRegistry {
    <#
    .SYNOPSIS
        Says what a registry change does to running jobs.
    .DESCRIPTION
        One result for each type that was on before and is off, or gone, now:
        WorkType (the key), Running (its running jobs; $null when the count
        could not be read), Stop (always false: its running jobs finish), and
        Reason. A type that stays on, or is turned on, gives no result.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Before,
        [Parameter(Mandatory)][System.Collections.IDictionary]$After,
        [Parameter()][System.Collections.IDictionary]$Running = @{}
    )

    if (-not (Test-SfWorkTypeRegistryMark -Registry $Before) -or -not (Test-SfWorkTypeRegistryMark -Registry $After)) {
        throw 'Not known: a work-type registry did not come through its reader. The factory did not compare the change.'
    }

    $afterByKey = @{}
    foreach ($entry in @($After['workTypes'])) { $afterByKey[$entry['key']] = $entry }

    foreach ($old in @($Before['workTypes'])) {
        if ($old['on'] -ne $true) { continue }
        $new = $afterByKey[$old['key']]
        if ($new -and $new['on'] -eq $true) { continue }

        $oldName = Join-SfWorkTypeName -Entries @($old) -Article
        $oldName = $oldName.Substring(0, 1).ToUpperInvariant() + $oldName.Substring(1)
        $first = if ($new) { "$oldName is off. It gets no new job." } else { "$oldName is no longer in the registry. It gets no new job." }
        $count = if ($Running.Contains($old['key'])) { $Running[$old['key']] } else { 0 }
        $tail = if ($null -eq $count) { 'The jobs that run on it finish. How many run is not known.' }
        elseif ($count -eq 0) { 'No job runs on it.' }
        elseif ($count -eq 1) { 'The 1 job that runs on it finishes.' }
        else { "The $count jobs that run on it finish." }

        [pscustomobject]@{ WorkType = $old['key']; Running = $count; Stop = $false; Reason = "$first $tail" }
    }
}
