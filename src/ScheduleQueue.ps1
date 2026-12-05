# Version History: v1.0.0 (2026-12-06) implemented ScheduleQueue and ScheduledJob for multi-step queuing and repeat intervals.
# Function Description: Manages one or more scheduled keystroke jobs in chronological order, including repeat-interval expansion.
# Usage Instructions: Dot-source from Send-DelayedKeys.ps1 or Pester unit tests.

Set-StrictMode -Version Latest

class ScheduledJob {
    [string]$Id
    [datetime]$FireAt
    [string]$Text
    [bool]$SendEnter
    [string]$DeliveryMode
    [string]$Status   # Pending | Sent | Failed | Cancelled

    ScheduledJob([datetime]$fireAt, [string]$text, [bool]$sendEnter, [string]$deliveryMode) {
        $this.Id           = ([guid]::NewGuid().ToString('N')).Substring(0, 8)
        $this.FireAt       = $fireAt
        $this.Text         = if ($null -eq $text) { '' } else { $text }
        $this.SendEnter    = $sendEnter
        $this.DeliveryMode = if ([string]::IsNullOrWhiteSpace($deliveryMode)) { 'Typing' } else { $deliveryMode }
        $this.Status       = 'Pending'
    }

    [string] GetSummary() {
        $action = if ([string]::IsNullOrEmpty($this.Text)) {
            '{ENTER}'
        } elseif ($this.SendEnter) {
            "'$($this.Text)' + {ENTER}"
        } else {
            "'$($this.Text)'"
        }
        return "$($this.FireAt.ToString('HH:mm:ss')) | $action [$($this.DeliveryMode)] ($($this.Status))"
    }
}

class ScheduleQueue {
    hidden [System.Collections.Generic.List[ScheduledJob]]$_jobs

    ScheduleQueue() {
        $this._jobs = New-Object 'System.Collections.Generic.List[ScheduledJob]'
    }

    <#
    .SYNOPSIS
        Adds a job (and optional repeated occurrences separated by repeatMinutes) to the queue.
    #>
    [ScheduledJob[]] AddJob(
        [datetime]$firstFireAt,
        [string]$text,
        [bool]$sendEnter,
        [string]$deliveryMode,
        [int]$repeatCount,
        [double]$repeatIntervalMinutes
    ) {
        if ($repeatCount -lt 1) {
            throw 'Repeat count must be at least 1.'
        }
        if ($repeatCount -gt 1 -and $repeatIntervalMinutes -le 0) {
            throw 'Repeat interval (minutes) must be greater than zero when Repeat Count > 1.'
        }

        $added = New-Object 'System.Collections.Generic.List[ScheduledJob]'
        for ($i = 0; $i -lt $repeatCount; $i++) {
            $when = $firstFireAt.AddMinutes($i * $repeatIntervalMinutes)
            $job  = [ScheduledJob]::new($when, $text, $sendEnter, $deliveryMode)
            $this._jobs.Add($job)
            $added.Add($job)
        }
        $this.SortByFireTime()
        return $added.ToArray()
    }

    [void] ClearPending() {
        for ($i = $this._jobs.Count - 1; $i -ge 0; $i--) {
            if ($this._jobs[$i].Status -eq 'Pending') {
                $this._jobs.RemoveAt($i)
            }
        }
    }

    [void] ClearAll() {
        $this._jobs.Clear()
    }

    [ScheduledJob[]] GetAllJobs() {
        return $this._jobs.ToArray()
    }

    [ScheduledJob[]] GetPendingJobs() {
        return @($this._jobs | Where-Object { $_.Status -eq 'Pending' })
    }

    [ScheduledJob] GetNextPending() {
        foreach ($job in $this._jobs) {
            if ($job.Status -eq 'Pending') {
                return $job
            }
        }
        return $null
    }

    [bool] HasPending() {
        return ($null -ne $this.GetNextPending())
    }

    hidden [void] SortByFireTime() {
        $sorted = @($this._jobs | Sort-Object FireAt)
        $this._jobs.Clear()
        foreach ($item in $sorted) {
            $this._jobs.Add($item)
        }
    }
}
