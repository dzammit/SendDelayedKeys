# Version History: v1.0.0 (2026-12-06) Win32 P/Invoke definitions compiled on load so downstream PowerShell classes resolve [DelayedKeysNative] at parse time.
# Function Description: Compiles the DelayedKeysNative C# Win32 interop helper once per PowerShell session.
# Usage Instructions: Dot-source first before NativeInterop.ps1 or any class referencing [DelayedKeysNative].

Set-StrictMode -Version Latest

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ('DelayedKeysNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class DelayedKeysNative {
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint SetThreadExecutionState(uint esFlags);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool IsWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool BringWindowToTop(IntPtr hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("kernel32.dll")]
    public static extern uint GetCurrentThreadId();

    [DllImport("user32.dll")]
    private static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);

    /// <summary>
    /// Prevents system sleep and display idle lock while enabled, or restores default power policy.
    /// PowerShell parses 0x80000000 as signed Int32, so keeping unsigned constants in C# avoids UInt32 overflow.
    /// </summary>
    public static uint KeepAwake(bool enable) {
        const uint ES_CONTINUOUS       = 0x80000000u;
        const uint ES_SYSTEM_REQUIRED  = 0x00000001u;
        const uint ES_DISPLAY_REQUIRED = 0x00000002u;
        return SetThreadExecutionState(enable
            ? (ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED)
            : ES_CONTINUOUS);
    }

    public static string ReadWindowTitle(IntPtr hWnd) {
        var sb = new StringBuilder(512);
        int len = GetWindowText(hWnd, sb, sb.Capacity);
        return len > 0 ? sb.ToString() : "(untitled window)";
    }

    public static bool FocusWindow(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) {
            return false;
        }
        if (IsIconic(hWnd)) {
            ShowWindow(hWnd, 9); // SW_RESTORE
        }

        uint dummy;
        IntPtr fg = GetForegroundWindow();
        uint fgThread = fg != IntPtr.Zero ? GetWindowThreadProcessId(fg, out dummy) : 0;
        uint targetThread = GetWindowThreadProcessId(hWnd, out dummy);
        uint curThread = GetCurrentThreadId();

        bool attachedFg = false;
        bool attachedTarget = false;
        try {
            if (fgThread != 0 && fgThread != curThread) {
                attachedFg = AttachThreadInput(curThread, fgThread, true);
            }
            if (targetThread != 0 && targetThread != curThread) {
                attachedTarget = AttachThreadInput(curThread, targetThread, true);
            }
            BringWindowToTop(hWnd);
            return SetForegroundWindow(hWnd);
        }
        finally {
            if (attachedTarget) { AttachThreadInput(curThread, targetThread, false); }
            if (attachedFg)     { AttachThreadInput(curThread, fgThread, false); }
        }
    }
}
'@
}
