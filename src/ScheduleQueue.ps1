# Version History: v1.1.0 (2026-12-06) Duration jobs now store relative Delay and are chained sequentially on ArmPendingJobs($startTime) when Start Countdown is clicked; v1.0.0 (2026-12-06) initial release.
# Function Description: Manages scheduled keystroke jobs (relative Duration or fixed ClockTime) and arms them cleanly when Start Countdown is pressed.
# Usage Instructions: Dot-source after TimeScheduleParser.ps1.

Set-StrictMode -Version Latest

class ScheduledJob {
    [string]$Id
    [ScheduleMode]$Mode
    [timespan]$Delay       # Used when Mode == Duration (relative offset from Start or previous Duration job)
    [datetime]$FireAt      # Resolved wall-clock fire time (set immediately for ClockTime, or on ArmPendingJobs for Duration)
    [bool]$IsArmed
    [string]$Text
    [bool]$SendEnter
    [string]$DeliveryMode
    [string]$Status        # Pending | Sent | Failed | Cancelled

    # Constructor for a fixed wall-clock job (backward-compatible)
    ScheduledJob([datetime]$fireAt, [string]$text, [bool]$sendEnter, [string]$deliveryMode) {
        $this.Id           = ([guid]::NewGuid().ToString('N')).Substring(0, 8)
        $this.Mode         = [ScheduleMode]::ClockTime
        $this.Delay        = [timespan]::Zero
        $this.FireAt       = $fireAt
        $this.IsArmed      = $true
        $this.Text         = if ($null -eq $text) { '' } else { $text }
        $this.SendEnter    = $sendEnter
        $this.DeliveryMode = if ([string]::IsNullOrWhiteSpace($deliveryMode)) { 'Typing' } else { $deliveryMode }
        $this.Status       = 'Pending'
    }

    # Constructor for a relative Duration job (armed when Start Countdown is clicked)
    ScheduledJob([timespan]$delay, [string]$text, [bool]$sendEnter, [string]$deliveryMode) {
        $this.Id           = ([guid]::NewGuid().ToString('N')).Substring(0, 8)
        $this.Mode         = [ScheduleMode]::Duration
        $this.Delay        = $delay
        $this.FireAt       = [datetime]::MinValue
        $this.IsArmed      = $false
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

        $whenLabel = if ($this.IsArmed -and $this.FireAt -ne [datetime]::MinValue) {
            $this.FireAt.ToString('HH:mm:ss')
        } else {
            "+" + [TimeScheduleParser]::FormatTimeSpan($this.Delay)
        }
        return "$whenLabel | $action [$($this.DeliveryMode)] ($($this.Status))"
    }
}

class ScheduleQueue {
    hidden [System.Collections.Generic.List[ScheduledJob]]$_jobs

    ScheduleQueue() {
        $this._jobs = New-Object 'System.Collections.Generic.List[ScheduledJob]'
    }

    <#
    .SYNOPSIS
        Adds one or more ClockTime jobs (separated by repeatIntervalMinutes) to the queue.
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
        $this.SortArmedJobs()
        return $added.ToArray()
    }

    <#
    .SYNOPSIS
        Adds one or more relative Duration jobs to the queue. Fire times are NOT frozen until
        ArmPendingJobs($startTime) is called when the user clicks Start Countdown.
    #>
    [ScheduledJob[]] AddDurationJob(
        [timespan]$firstDelay,
        [string]$text,
        [bool]$sendEnter,
        [string]$deliveryMode,
        [int]$repeatCount,
        [double]$repeatIntervalMinutes
    ) {
        if ($firstDelay.TotalSeconds -le 0) {
            throw 'Duration must be greater than zero.'
        }
        if ($repeatCount -lt 1) {
            throw 'Repeat count must be at least 1.'
        }
        if ($repeatCount -gt 1 -and $repeatIntervalMinutes -le 0) {
            throw 'Repeat interval (minutes) must be greater than zero when Repeat Count > 1.'
        }

        $added = New-Object 'System.Collections.Generic.List[ScheduledJob]'
        for ($i = 0; $i -lt $repeatCount; $i++) {
            $stepDelay = if ($i -eq 0) { $firstDelay } else { [timespan]::FromMinutes($repeatIntervalMinutes) }
            $job = [ScheduledJob]::new($stepDelay, $text, $sendEnter, $deliveryMode)
            $this._jobs.Add($job)
            $added.Add($job)
        }
        return $added.ToArray()
    }

    <#
    .SYNOPSIS
        Arms all Pending jobs relative to $startTime:
        - Duration jobs chain sequentially from $startTime (e.g. 1m abc, then 1m def -> +1m, +2m).
        - ClockTime jobs retain their fixed clock time (rolling to tomorrow if already passed before Start).
    #>
    [void] ArmPendingJobs([datetime]$startTime) {
        $cursor = $startTime
        foreach ($job in $this._jobs) {
            if ($job.Status -ne 'Pending') { continue }
            if ($job.Mode -eq [ScheduleMode]::Duration) {
                $cursor = $cursor.Add($job.Delay)
                $job.FireAt  = $cursor
                $job.IsArmed = $true
            } else {
                if ($job.FireAt -le $startTime) {
                    $job.FireAt = $startTime.Date.Add($job.FireAt.TimeOfDay)
                    if ($job.FireAt -le $startTime) {
                        $job.FireAt = $job.FireAt.AddDays(1)
                    }
                }
                $job.IsArmed = $true
            }
        }
        $this.SortArmedJobs()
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

    hidden [void] SortArmedJobs() {
        # Only sort when all pending jobs have armed FireAt timestamps; otherwise preserve insertion order.
        foreach ($job in $this._jobs) {
            if ($job.Status -eq 'Pending' -and -not $job.IsArmed) { return }
        }
        $sorted = @($this._jobs | Sort-Object FireAt)
        $this._jobs.Clear()
        foreach ($item in $sorted) {
            $this._jobs.Add($item)
        }
    }
}
