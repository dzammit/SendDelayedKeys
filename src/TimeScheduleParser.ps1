# Version History: v1.2.0 (2026-12-06) added ScheduleMode (Duration vs ClockTime), hh:mm:ss / mm:ss / 30s duration parsing, and mode-aware AddMinutesToSpec; v1.1.0 (2026-12-06) added AddMinutesToSpec; v1.0.0 (2026-12-06) initial release.
# Function Description: Parses user-entered durations (hh:mm:ss, mm:ss, 30s, minutes) or clock times (24h/12h), detects AM/PM, and escapes text for WScript.Shell SendKeys.
# Usage Instructions: Dot-source from Send-DelayedKeys.ps1 or Pester unit tests.

Set-StrictMode -Version Latest

enum ScheduleMode {
    Duration
    ClockTime
}

class TimeScheduleParser {
    # Exact clock formats tried before culture fallback so 24h and 12h inputs behave consistently everywhere.
    static [string[]]$ClockFormats = @(
        'HH:mm', 'H:mm', 'HH:mm:ss', 'H:mm:ss',
        'h:mm tt', 'hh:mm tt', 'h:mm:ss tt', 'hh:mm:ss tt',
        'h tt', 'hh tt'
    )

    static [bool] ContainsAmPm([string]$spec) {
        if ([string]::IsNullOrWhiteSpace($spec)) { return $false }
        return ($spec -match '(?i)(^|\d|\s)(am|pm)\s*$')
    }

    <#
    .SYNOPSIS
        Parses a duration string into a positive [timespan].
        Supports:
          - Plain minutes: "10", "1.5"
          - Unit suffixes: "30s", "1m", "1m30s", "1h2m3s"
          - Colon formats: "mm:ss" (e.g. "01:30") and "hh:mm:ss" (e.g. "00:01:30")
    #>
    static [timespan] ResolveDuration([string]$spec) {
        if ([string]::IsNullOrWhiteSpace($spec)) {
            throw 'Duration cannot be empty.'
        }

        $trimmed = $spec.Trim()

        # Plain numeric input = minutes (e.g. "10", "1.5")
        if ($trimmed -match '^\d+(\.\d+)?$') {
            $minutes = [double]::Parse($trimmed, [System.Globalization.CultureInfo]::InvariantCulture)
            if ($minutes -le 0) {
                throw 'Duration must be greater than zero.'
            }
            return [timespan]::FromMinutes($minutes)
        }

        # Compact unit form: e.g. "30s", "1m", "1m30s", "1h 2m 3s"
        if ($trimmed -match '(?i)[hms]' -and $trimmed -match '(?i)^(?:(\d+(?:\.\d+)?)\s*h)?\s*(?:(\d+(?:\.\d+)?)\s*m)?\s*(?:(\d+(?:\.\d+)?)\s*s)?$') {
            $h = if ($Matches[1]) { [double]::Parse($Matches[1], [System.Globalization.CultureInfo]::InvariantCulture) } else { 0.0 }
            $m = if ($Matches[2]) { [double]::Parse($Matches[2], [System.Globalization.CultureInfo]::InvariantCulture) } else { 0.0 }
            $s = if ($Matches[3]) { [double]::Parse($Matches[3], [System.Globalization.CultureInfo]::InvariantCulture) } else { 0.0 }
            $ts = [timespan]::FromSeconds(($h * 3600.0) + ($m * 60.0) + $s)
            if ($ts.TotalSeconds -le 0) {
                throw 'Duration must be greater than zero.'
            }
            return $ts
        }

        # hh:mm:ss
        if ($trimmed -match '^(\d+):(\d{1,2}):(\d{1,2})$') {
            $h = [int]$Matches[1]; $m = [int]$Matches[2]; $s = [int]$Matches[3]
            if ($m -ge 60 -or $s -ge 60) {
                throw "Invalid duration '$spec'. Minutes and seconds must be under 60."
            }
            $ts = New-TimeSpan -Hours $h -Minutes $m -Seconds $s
            if ($ts.TotalSeconds -le 0) {
                throw 'Duration must be greater than zero.'
            }
            return $ts
        }

        # mm:ss
        if ($trimmed -match '^(\d+):(\d{1,2})$') {
            $m = [int]$Matches[1]; $s = [int]$Matches[2]
            if ($s -ge 60) {
                throw "Invalid duration '$spec'. Seconds must be under 60."
            }
            $ts = New-TimeSpan -Minutes $m -Seconds $s
            if ($ts.TotalSeconds -le 0) {
                throw 'Duration must be greater than zero.'
            }
            return $ts
        }

        throw "Could not parse duration '$spec'. Use minutes (e.g. 10), seconds (e.g. 30s), mm:ss (e.g. 01:30), or hh:mm:ss (e.g. 00:01:30)."
    }

    <#
    .SYNOPSIS
        Parses a clock time string (24h or 12h AM/PM) into the next future [datetime].
    #>
    static [datetime] ResolveClockTime([string]$spec, [datetime]$now) {
        if ([string]::IsNullOrWhiteSpace($spec)) {
            throw 'Clock time cannot be empty.'
        }

        $trimmed = $spec.Trim()
        $normalised = [regex]::Replace($trimmed, '(?i)(\d)(am|pm)$', '$1 $2')
        $parsed = [datetime]::MinValue
        $styles = [System.Globalization.DateTimeStyles]::NoCurrentDateDefault

        $ok = [datetime]::TryParseExact(
            $normalised,
            [TimeScheduleParser]::ClockFormats,
            [System.Globalization.CultureInfo]::InvariantCulture,
            $styles,
            [ref]$parsed
        )

        if (-not $ok) {
            $ok = [datetime]::TryParse($normalised, [ref]$parsed)
        }

        if (-not $ok) {
            throw "Could not parse clock time '$spec'. Enter a time such as 00:20:30 or 12:20 AM."
        }

        $candidate = $now.Date.Add($parsed.TimeOfDay)
        if ($candidate -le $now) {
            $candidate = $candidate.AddDays(1)
        }
        return $candidate
    }

    <#
    .SYNOPSIS
        Explicitly resolves a spec under a declared ScheduleMode (Duration or ClockTime).
    #>
    static [datetime] ResolveTargetTime([string]$spec, [ScheduleMode]$mode, [datetime]$now) {
        if ($mode -eq [ScheduleMode]::Duration) {
            $delay = [TimeScheduleParser]::ResolveDuration($spec)
            return $now.Add($delay)
        }
        return [TimeScheduleParser]::ResolveClockTime($spec, $now)
    }

    <#
    .SYNOPSIS
        Auto-detecting overload for CLI / backward compatibility:
        - Numeric or h/m/s suffix -> Duration
        - Clock format (HH:mm, HH:mm:ss, AM/PM) -> ClockTime
    #>
    static [datetime] ResolveTargetTime([string]$spec, [datetime]$now) {
        if ([string]::IsNullOrWhiteSpace($spec)) {
            throw 'Target time or delay cannot be empty.'
        }
        $trimmed = $spec.Trim()
        if (($trimmed -match '^\d+(\.\d+)?$') -or ($trimmed -match '(?i)^(?:\d+(?:\.\d+)?\s*[hms]\s*)+$')) {
            return [TimeScheduleParser]::ResolveTargetTime($trimmed, [ScheduleMode]::Duration, $now)
        }
        return [TimeScheduleParser]::ResolveClockTime($trimmed, $now)
    }

    static [datetime] ResolveTargetTime([string]$spec) {
        return [TimeScheduleParser]::ResolveTargetTime($spec, (Get-Date))
    }

    <#
    .SYNOPSIS
        Adds deltaMinutes to an existing spec while preserving its ScheduleMode and format.
    #>
    static [string] AddMinutesToSpec([string]$currentSpec, [double]$deltaMinutes, [ScheduleMode]$mode, [datetime]$now) {
        if ($deltaMinutes -le 0) {
            throw 'Delta minutes must be greater than zero.'
        }

        if ($mode -eq [ScheduleMode]::Duration) {
            if ([string]::IsNullOrWhiteSpace($currentSpec)) {
                return ([TimeScheduleParser]::FormatNumber($deltaMinutes))
            }
            $trimmed = $currentSpec.Trim()
            # Plain number stays plain number (minutes)
            if ($trimmed -match '^\d+(\.\d+)?$') {
                $existing = [double]::Parse($trimmed, [System.Globalization.CultureInfo]::InvariantCulture)
                return ([TimeScheduleParser]::FormatNumber($existing + $deltaMinutes))
            }
            try {
                $ts = [TimeScheduleParser]::ResolveDuration($trimmed).Add([timespan]::FromMinutes($deltaMinutes))
                if ($trimmed -match '^\d+:\d{1,2}:\d{1,2}$' -or $ts.TotalHours -ge 1) {
                    return ('{0:00}:{1:00}:{2:00}' -f [int][math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds)
                }
                if ($trimmed -match '^\d+:\d{1,2}$' -or $ts.Seconds -ne 0) {
                    return ('{0:00}:{1:00}:{2:00}' -f [int][math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds)
                }
                return ([TimeScheduleParser]::FormatNumber($ts.TotalMinutes))
            }
            catch {
                return ([TimeScheduleParser]::FormatNumber($deltaMinutes))
            }
        }

        # ClockTime mode
        if ([string]::IsNullOrWhiteSpace($currentSpec)) {
            return $now.AddMinutes($deltaMinutes).ToString('HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
        }

        $trimmed = $currentSpec.Trim()
        try {
            $resolved = [TimeScheduleParser]::ResolveClockTime($trimmed, $now)
            $updated  = $resolved.AddMinutes($deltaMinutes)
            $hasSeconds = ($trimmed -match ':\d{2}:\d{2}')
            if ([TimeScheduleParser]::ContainsAmPm($trimmed)) {
                $fmt = if ($hasSeconds) { 'h:mm:ss tt' } else { 'h:mm tt' }
                return $updated.ToString($fmt, [System.Globalization.CultureInfo]::InvariantCulture)
            }
            $fmt24 = if ($hasSeconds) { 'HH:mm:ss' } else { 'HH:mm' }
            return $updated.ToString($fmt24, [System.Globalization.CultureInfo]::InvariantCulture)
        }
        catch {
            return $now.AddMinutes($deltaMinutes).ToString('HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
        }
    }

    # Backward-compatible auto-detecting overloads for AddMinutesToSpec
    static [string] AddMinutesToSpec([string]$currentSpec, [double]$deltaMinutes, [datetime]$now) {
        $trimmed = if ($null -eq $currentSpec) { '' } else { $currentSpec.Trim() }
        $mode = if ([string]::IsNullOrWhiteSpace($trimmed) -or ($trimmed -match '^\d+(\.\d+)?$')) {
            [ScheduleMode]::Duration
        } else {
            [ScheduleMode]::ClockTime
        }
        return [TimeScheduleParser]::AddMinutesToSpec($currentSpec, $deltaMinutes, $mode, $now)
    }

    static [string] AddMinutesToSpec([string]$currentSpec, [double]$deltaMinutes) {
        return [TimeScheduleParser]::AddMinutesToSpec($currentSpec, $deltaMinutes, (Get-Date))
    }

    static [string] FormatTimeSpan([timespan]$ts) {
        return ('{0:00}:{1:00}:{2:00}' -f [int][math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds)
    }

    hidden static [string] FormatNumber([double]$val) {
        if ([math]::Abs($val - [math]::Round($val)) -lt 0.000001) {
            return ([int64][math]::Round($val)).ToString([System.Globalization.CultureInfo]::InvariantCulture)
        }
        return $val.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture)
    }

    <#
    .SYNOPSIS
        Escapes characters that WScript.Shell SendKeys treats as modifiers or grouping tokens.
    #>
    static [string] EscapeSendKeys([string]$value) {
        if ([string]::IsNullOrEmpty($value)) {
            return ''
        }
        return [regex]::Replace($value, '([+^%~(){}\[\]])', '{$1}')
    }
}
