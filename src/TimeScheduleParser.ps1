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
        Escapes characters that WScript.Shell SendKeys treats as modifiers or grouping tokens.
    #>
    static [string] EscapeSendKeys([string]$value) {
        if ([string]::IsNullOrEmpty($value)) {
            return ''
        }
        return [regex]::Replace($value, '([+^%~(){}\[\]])', '{$1}')
    }
}
