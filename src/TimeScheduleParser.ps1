# Version History: v1.0.0 (2026-12-06) extracted authoritative time/delay parser and SendKeys escaping into TimeScheduleParser class.
# Function Description: Parses user-entered clock times or relative minute delays and escapes text safely for WScript.Shell SendKeys.
# Usage Instructions: Dot-source from Send-DelayedKeys.ps1 or Pester unit tests.

Set-StrictMode -Version Latest

class TimeScheduleParser {
    # Exact clock formats tried before culture fallback so 24h and 12h inputs behave consistently everywhere.
    static [string[]]$ClockFormats = @(
        'HH:mm', 'H:mm', 'HH:mm:ss', 'H:mm:ss',
        'h:mm tt', 'hh:mm tt', 'h:mm:ss tt', 'hh:mm:ss tt',
        'h tt', 'hh tt'
    )

    <#
    .SYNOPSIS
        Resolves either a relative delay in minutes (e.g. "12", "1.5") or a clock time
        (e.g. "00:20:30", "12:20 AM") into the next future [datetime].
    #>
    static [datetime] ResolveTargetTime([string]$spec, [datetime]$now) {
        if ([string]::IsNullOrWhiteSpace($spec)) {
            throw 'Target time or delay cannot be empty.'
        }

        $trimmed = $spec.Trim()

        # Numeric input = relative minutes from $now.
        if ($trimmed -match '^\d+(\.\d+)?$') {
            $minutes = [double]::Parse($trimmed, [System.Globalization.CultureInfo]::InvariantCulture)
            if ($minutes -le 0) {
                throw 'Delay in minutes must be greater than zero.'
            }
            return $now.AddMinutes($minutes)
        }

        # Allow compact 12-hour input like "12:20am" by inserting a space before AM/PM.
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
            throw "Could not parse '$spec'. Enter minutes (e.g. 12) or a clock time (e.g. 00:20 or 12:20 AM)."
        }

        # Anchor to today; roll to tomorrow if the clock time has already passed.
        $candidate = $now.Date.Add($parsed.TimeOfDay)
        if ($candidate -le $now) {
            $candidate = $candidate.AddDays(1)
        }
        return $candidate
    }

    static [datetime] ResolveTargetTime([string]$spec) {
        return [TimeScheduleParser]::ResolveTargetTime($spec, (Get-Date))
    }

    <#
    .SYNOPSIS
        Adds deltaMinutes to an existing time/duration spec while preserving its format:
        - Numeric duration ("10", "1.5") stays a numeric duration ("15", "6.5").
        - 12-hour clock ("12:20 AM") stays 12-hour clock ("12:25 AM").
        - 24-hour clock ("16:46:00" or "23:55") stays 24-hour clock ("16:51:00" or "00:05").
    #>
    static [string] AddMinutesToSpec([string]$currentSpec, [double]$deltaMinutes, [datetime]$now) {
        if ($deltaMinutes -le 0) {
            throw 'Delta minutes must be greater than zero.'
        }

        if ([string]::IsNullOrWhiteSpace($currentSpec)) {
            return ([TimeScheduleParser]::FormatNumber($deltaMinutes))
        }

        $trimmed = $currentSpec.Trim()

        # Duration mode: keep as minutes and add directly.
        if ($trimmed -match '^\d+(\.\d+)?$') {
            $existing = [double]::Parse($trimmed, [System.Globalization.CultureInfo]::InvariantCulture)
            return ([TimeScheduleParser]::FormatNumber($existing + $deltaMinutes))
        }

        # Clock mode: parse existing clock time, add delta, and preserve 12h/24h + seconds precision.
        try {
            $resolved = [TimeScheduleParser]::ResolveTargetTime($trimmed, $now)
            $updated  = $resolved.AddMinutes($deltaMinutes)
            $hasSeconds = ($trimmed -match ':\d{2}:\d{2}')
            if ($trimmed -match '(?i)(am|pm)\s*$') {
                $fmt = if ($hasSeconds) { 'h:mm:ss tt' } else { 'h:mm tt' }
                return $updated.ToString($fmt, [System.Globalization.CultureInfo]::InvariantCulture)
            }
            $fmt24 = if ($hasSeconds) { 'HH:mm:ss' } else { 'HH:mm' }
            return $updated.ToString($fmt24, [System.Globalization.CultureInfo]::InvariantCulture)
        }
        catch {
            # If the box contains unparseable text, fall back to a clean duration value.
            return ([TimeScheduleParser]::FormatNumber($deltaMinutes))
        }
    }

    static [string] AddMinutesToSpec([string]$currentSpec, [double]$deltaMinutes) {
        return [TimeScheduleParser]::AddMinutesToSpec($currentSpec, $deltaMinutes, (Get-Date))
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
