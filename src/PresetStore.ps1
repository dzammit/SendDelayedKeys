# Version History: v1.0.0 (2026-12-06) implemented JSON-backed PresetStore in %APPDATA%\SendDelayedKeys\presets.json.
# Function Description: Stores, loads, saves, and deletes reusable keystroke presets for SendDelayedKeys.
# Usage Instructions: Dot-source from Send-DelayedKeys.ps1 or Pester unit tests.

Set-StrictMode -Version Latest

class KeyPreset {
    [string]$Name
    [string]$WhenSpec
    [string]$Text
    [bool]$SendEnter
    [string]$DeliveryMode
    [string]$TargetProcessName
    [string]$TargetWindowTitle
    [string]$ScheduleMode

    KeyPreset([string]$name, [string]$whenSpec, [string]$text, [bool]$sendEnter, [string]$deliveryMode) {
        $this.Name              = $name
        $this.WhenSpec          = $whenSpec
        $this.Text              = $text
        $this.SendEnter         = $sendEnter
        $this.DeliveryMode      = if ([string]::IsNullOrWhiteSpace($deliveryMode)) { 'Typing' } else { $deliveryMode }
        $this.TargetProcessName = ''
        $this.TargetWindowTitle = ''
        $this.ScheduleMode      = 'Duration'
    }

    KeyPreset([string]$name, [string]$whenSpec, [string]$text, [bool]$sendEnter, [string]$deliveryMode, [string]$targetProcessName, [string]$targetWindowTitle, [string]$scheduleMode) {
        $this.Name              = $name
        $this.WhenSpec          = $whenSpec
        $this.Text              = $text
        $this.SendEnter         = $sendEnter
        $this.DeliveryMode      = if ([string]::IsNullOrWhiteSpace($deliveryMode)) { 'Typing' } else { $deliveryMode }
        $this.TargetProcessName = if ($null -eq $targetProcessName) { '' } else { $targetProcessName }
        $this.TargetWindowTitle = if ($null -eq $targetWindowTitle) { '' } else { $targetWindowTitle }
        $this.ScheduleMode      = if ([string]::IsNullOrWhiteSpace($scheduleMode)) { 'Duration' } else { $scheduleMode }
    }
}

class PresetStore {
    [string]$FilePath

    PresetStore() {
        $baseDir = Join-Path $env:APPDATA 'SendDelayedKeys'
        $this.FilePath = Join-Path $baseDir 'presets.json'
    }

    PresetStore([string]$customPath) {
        $this.FilePath = $customPath
    }

    [KeyPreset[]] GetDefaultPresets() {
        return @(
            [KeyPreset]::new('Press Enter only (10m)',      '10',       '',         $true, 'Typing'),
            [KeyPreset]::new('Resume AI CLI ("continue")',  '15',       'continue', $true, 'Typing'),
            [KeyPreset]::new('Confirm prompt ("y" + Enter)','5',        'y',        $true, 'Typing')
        )
    }

    [KeyPreset[]] Load() {
        if (-not (Test-Path -LiteralPath $this.FilePath -PathType Leaf)) {
            return $this.GetDefaultPresets()
        }

        try {
            $raw = Get-Content -LiteralPath $this.FilePath -Raw -Encoding UTF8
            if ([string]::IsNullOrWhiteSpace($raw)) {
                return $this.GetDefaultPresets()
            }
            $parsed = @($raw | ConvertFrom-Json)
            $list = New-Object 'System.Collections.Generic.List[KeyPreset]'
            foreach ($item in $parsed) {
                if ([string]::IsNullOrWhiteSpace($item.Name)) { continue }
                $mode = if ($item.PSObject.Properties['DeliveryMode'] -and -not [string]::IsNullOrWhiteSpace($item.DeliveryMode)) {
                    [string]$item.DeliveryMode
                } else {
                    'Typing'
                }
                $tProc = if ($item.PSObject.Properties['TargetProcessName'] -and $null -ne $item.TargetProcessName) {
                    [string]$item.TargetProcessName
                } else {
                    ''
                }
                $tTitle = if ($item.PSObject.Properties['TargetWindowTitle'] -and $null -ne $item.TargetWindowTitle) {
                    [string]$item.TargetWindowTitle
                } else {
                    ''
                }
                $sMode = if ($item.PSObject.Properties['ScheduleMode'] -and -not [string]::IsNullOrWhiteSpace($item.ScheduleMode)) {
                    [string]$item.ScheduleMode
                } else {
                    'Duration'
                }
                $list.Add([KeyPreset]::new(
                    [string]$item.Name,
                    [string]$item.WhenSpec,
                    [string]$item.Text,
                    [bool]$item.SendEnter,
                    $mode,
                    $tProc,
                    $tTitle,
                    $sMode
                ))
            }
            if ($list.Count -eq 0) {
                return $this.GetDefaultPresets()
            }
            return $list.ToArray()
        }
        catch {
            return $this.GetDefaultPresets()
        }
    }

    [void] SaveAll([KeyPreset[]]$presets) {
        $dir = Split-Path -Parent $this.FilePath
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }

        # Serialize with UTF-8 (no BOM) so JSON stays clean across tools.
        $json = ConvertTo-Json -InputObject @($presets) -Depth 4
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($this.FilePath, $json, $utf8NoBom)
    }

    [KeyPreset[]] Upsert([KeyPreset]$preset) {
        if ([string]::IsNullOrWhiteSpace($preset.Name)) {
            throw 'Preset name cannot be empty.'
        }

        $existing = New-Object 'System.Collections.Generic.List[KeyPreset]'
        $replaced = $false
        foreach ($p in $this.Load()) {
            if ($p.Name -ieq $preset.Name) {
                $existing.Add($preset)
                $replaced = $true
            } else {
                $existing.Add($p)
            }
        }
        if (-not $replaced) {
            $existing.Add($preset)
        }

        $result = $existing.ToArray()
        $this.SaveAll($result)
        return $result
    }

    [KeyPreset[]] Delete([string]$name) {
        $remaining = @($this.Load() | Where-Object { $_.Name -ine $name })
        $this.SaveAll($remaining)
        return $remaining
    }
}
