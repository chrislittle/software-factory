function Invoke-SfCloudWorkerStart {
    <#
    .SYNOPSIS
        One run of the cloud scheduled task of a Claude cloud work type: it
        says whether the session starts a worker for one job ticket.
    .DESCRIPTION
        Design section 7, How a worker starts, the place anthropic-cloud
        (SF-WORKER-START-CLOUD-1). The fixed prompt of the cloud scheduled
        task (cloud-worker, cloud-reviewer or cloud-security-reviewer
        .prompt.md in src/routines/) runs only this command to
        decide a start. The model never decides one.

        The rules live in Invoke-SfWorkerStartOnEvent, which the start of the
        Copilot cloud agent uses too (Invoke-SfCopilotAgentStart). The order,
        each part safe to run again (CLAUDE.md hard rule 3):
          1. read the settings file and the work-type registry from the
             target's default branch;
          2. read the job ticket and its comments fresh, and decide
             (Get-SfCloudWorkerStartDecision): the start record counts only
             from a coordinator source, and it starts nothing with its end
             record, for another work type, or with a claim of another run.
             It takes the oldest start record that is free. While the
             factory is paused, or the pause is Not known, it starts
             nothing (design section 14.2);
          3. build the script input and read the start script from the
             default branch. A run that cannot do both posts nothing;
          4. post one claim on the job ticket, wait, read the job ticket
             again, and decide again: only the lowest claim starts. A run
             whose claim lost looks for another start record, at most 3
             claims in one run;
          5. run the start script (Invoke-SfWorkerScript) and read its answer
             (ConvertFrom-SfWorkerScriptResult):
             started          the session is the worker;
             refused, failed  the run writes the end record with failed;
             already-running  nothing more;
             Not known        the run writes nothing: the time limit of the
                              work type ends the wait (design section 14.3).
        The run writes at most four comments: 3 claims, and the end record
        with failed. It writes no label, and it never moves a job.

        -Issue is the number that the event names, or none.
    .OUTPUTS
        An object with Start ($true only when the session starts the worker)
        and Report: the lines for the session. The first line is
        "Start: yes" or "Start: no" (Get-SfCloudWorkerReport).
    .EXAMPLE
        (Invoke-SfCloudWorkerStart -Repository contoso/target -Issue 7 -WorkType claude-cloud-builder).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^(none|[1-9][0-9]{0,9})$')][string]$Issue,
        [Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+(-[a-z0-9]+)*$')][string]$WorkType
    )
    $run = Invoke-SfWorkerStartOnEvent -Repository $Repository -Issue $Issue -WorkType $WorkType -Place anthropic-cloud
    if ($run.Started) { return [pscustomobject]@{ Start = $true; Report = (Get-SfCloudWorkerReport -Worker $run.Worker -Entry $run.Entry -Job $run.Job) } }
    [pscustomobject]@{ Start = $false; Report = (Get-SfCloudWorkerReport -Reason $run.Reason) }
}
