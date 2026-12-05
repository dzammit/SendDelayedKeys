# Version History: v1.0.0 (2026-12-06) programmatic 32x32 app and tray icon builder.
# Function Description: Generates a crisp dark-slate and blue clock icon in memory for the window title bar, taskbar, and system tray.
# Usage Instructions: Dot-source from MainWindow.ps1 and call [AppIconBuilder]::CreateAppIcon().

Set-StrictMode -Version Latest

class AppIconBuilder {
    static [System.Drawing.Icon] CreateAppIcon() {
        Add-Type -AssemblyName System.Drawing
        $bmp = New-Object System.Drawing.Bitmap(32, 32)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        try {
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g.Clear([System.Drawing.Color]::Transparent)

            # Rounded dark slate badge
            $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(24, 26, 32))
            $ringPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 139, 253), 2.5)
            $handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(236, 240, 245), 2.2)
            $dotBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(46, 160, 67))
            try {
                $g.FillEllipse($bgBrush, 2, 2, 28, 28)
                $g.DrawEllipse($ringPen, 3, 3, 26, 26)
                # Clock hands (12:20 motif)
                $g.DrawLine($handPen, 16, 16, 16, 8)
                $g.DrawLine($handPen, 16, 16, 22, 19)
                # Green accent centre dot
                $g.FillEllipse($dotBrush, 14, 14, 4, 4)
            }
            finally {
                $bgBrush.Dispose()
                $ringPen.Dispose()
                $handPen.Dispose()
                $dotBrush.Dispose()
            }

            $hIcon = $bmp.GetHicon()
            return [System.Drawing.Icon]::FromHandle($hIcon)
        }
        finally {
            $g.Dispose()
            $bmp.Dispose()
        }
    }
}
