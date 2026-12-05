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
}
