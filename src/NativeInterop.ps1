# Version History: v1.0.1 (2026-12-06) separated NativeApi.ps1 so [DelayedKeysNative] is loaded before WindowTarget parses; renamed local variable to avoid property collision.
# Function Description: Provides the WindowTarget OOP wrapper around a Win32 window handle.
# Usage Instructions: Dot-source after src\NativeApi.ps1.

Set-StrictMode -Version Latest

class WindowTarget {
    [IntPtr]$Hwnd
    [string]$Title
    [string]$ProcessName
    [uint32]$ProcessId

    WindowTarget([IntPtr]$hwnd, [string]$winTitle, [string]$processName, [uint32]$processId) {
        $this.Hwnd        = $hwnd
        $this.Title       = $winTitle
        $this.ProcessName = $processName
        $this.ProcessId   = $processId
    }

    [string] GetDisplayLabel() {
        return "[$($this.ProcessName)] $($this.Title)"
    }

    [bool] IsAlive() {
        return ($this.Hwnd -ne [IntPtr]::Zero) -and [DelayedKeysNative]::IsWindow($this.Hwnd)
    }

    static [WindowTarget] FromHandle([IntPtr]$hwnd) {
        $winTitle = [DelayedKeysNative]::ReadWindowTitle($hwnd)
        [uint32]$procId = 0
        [void][DelayedKeysNative]::GetWindowThreadProcessId($hwnd, [ref]$procId)
        $procName = 'unknown'
        if ($procId -gt 0) {
            try {
                $procName = (Get-Process -Id $procId -ErrorAction Stop).ProcessName
            }
            catch {
                $procName = "PID $procId"
            }
        }
        return [WindowTarget]::new($hwnd, $winTitle, $procName, $procId)
    }

    <#
    .SYNOPSIS
        Locates a currently open window matching a saved preset's ProcessName and Title.
        Prefers exact title match, then partial title match, then same process if unique.
    #>
    static [WindowTarget] FindByMatch([string]$processName, [string]$title) {
        if ([string]::IsNullOrWhiteSpace($processName) -and [string]::IsNullOrWhiteSpace($title)) {
            return $null
        }

        $candidates = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
            $_.MainWindowHandle -ne [IntPtr]::Zero -and
            ([string]::IsNullOrWhiteSpace($processName) -or $_.ProcessName -ieq $processName)
        })

        if ($candidates.Count -eq 0) {
            return $null
        }

        if (-not [string]::IsNullOrWhiteSpace($title)) {
            $exact = $candidates | Where-Object { $_.MainWindowTitle -ieq $title } | Select-Object -First 1
            if ($null -ne $exact) {
                return [WindowTarget]::FromHandle($exact.MainWindowHandle)
            }
            $partial = $candidates | Where-Object { $_.MainWindowTitle -like "*$title*" } | Select-Object -First 1
            if ($null -ne $partial) {
                return [WindowTarget]::FromHandle($partial.MainWindowHandle)
            }
        }

        if ($candidates.Count -eq 1) {
            return [WindowTarget]::FromHandle($candidates[0].MainWindowHandle)
        }

        return $null
    }
}
