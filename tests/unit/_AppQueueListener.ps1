# A stand-in for the listener of Start-SfApp, for the tests of its loop
# (SF-APP-QUEUE-TEST-TIME-1).
#
# The tests gave the loop 1 second for all its requests. A slow GitHub machine
# answered 61 of 72 in that time, and main was red with nothing wrong in the
# code. So the loop now ends when the last request has its answer, and no test
# depends on the speed of the machine.

function New-SfQueueListener {
    <# Gives each name as one request. The wait after the last one ends the loop. #>
    param([string[]]$Names)
    $contexts = [System.Collections.Generic.Queue[object]]::new()
    foreach ($n in $Names) { $contexts.Enqueue($n) }
    # The loop waits only when no request is left, so this Wait is the end. A
    # check for a waiting owner action reads IsCompleted, and never waits.
    $noMore = [pscustomobject]@{ IsCompleted = $false }
    $noMore | Add-Member -MemberType ScriptMethod -Name Wait -Value { throw 'SF-TEST-QUEUE-EMPTY' }
    $listener = [pscustomobject]@{ Queue = $contexts; NoMore = $noMore }
    $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
        if ($this.Queue.Count) { return [System.Threading.Tasks.Task]::FromResult([object]$this.Queue.Dequeue()) }
        $this.NoMore
    }
    $listener
}

function New-SfListenerUntilDone {
    <#
        The real listener, for a test with a client in a second runspace. The
        wait for a request that does not come ends the loop when the client
        has all its answers (-Client is the handle of its BeginInvoke).
    #>
    param([Parameter(Mandatory)][object]$Listener, [Parameter(Mandatory)][object]$Client)
    $wrap = [pscustomobject]@{ Listener = $Listener; Client = $Client }
    $wrap | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
        $next = [pscustomobject]@{ Task = $this.Listener.GetContextAsync(); Client = $this.Client }
        $next | Add-Member -MemberType ScriptProperty -Name IsCompleted -Value { $this.Task.IsCompleted }
        $next | Add-Member -MemberType ScriptProperty -Name Result -Value { $this.Task.Result }
        $next | Add-Member -MemberType ScriptMethod -Name Wait -Value {
            param($Milliseconds)
            if ($this.Task.Wait([int]$Milliseconds)) { return $true }
            if ($this.Client.IsCompleted) { throw 'SF-TEST-QUEUE-EMPTY' }
            $false
        }
        $next
    }
    $wrap
}

function Invoke-SfUntilQueueEmpty {
    <# Runs the loop to the end of its queue. Any other error goes to the test, and so does a loop that ended before it. #>
    param([Parameter(Mandatory)][scriptblock]$Run)
    try { & $Run }
    catch {
        if ($_.Exception.Message -like '*SF-TEST-QUEUE-EMPTY*') { return }
        throw
    }
    throw 'The loop ended before it answered each request.'
}
