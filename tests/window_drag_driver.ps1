# Real-mouse driver for tests/window_move_check.gd (Windows, PowerShell 5.1).
# Starts the windowed check, waits for its "MOVECHECK grip=" line, then uses the
# real Windows mouse (SetCursorPos + mouse_event) to press on the grip and drag:
# first about 300 px left / 200 px up, then far past the bottom-right corner.
# After each drag it reads the real window rectangle with GetWindowRect.
# Don't touch the mouse while it runs (about 10 s).
#   powershell -ExecutionPolicy Bypass -File tests\window_drag_driver.ps1 [-Exe <godot or game exe>] [-Mode os|manual]
param([string]$Exe = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe",
      [string]$Mode = "os", [string]$Project = (Split-Path $PSScriptRoot -Parent),
      [switch]$GameExe)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class M {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  public struct RECT { public int L, T, R, B; }
}
"@
$log = Join-Path $env:TEMP "ck_window_check.log"
Remove-Item $log -ErrorAction SilentlyContinue
if ($GameExe) { $args2 = @("--", "--movecheck") } else { $args2 = @("--path", "`"$Project`"", "-s", "res://tests/window_move_check.gd") }
$args2 += @("--", "--mode=$Mode")
$p = Start-Process -FilePath $Exe -ArgumentList $args2 -RedirectStandardOutput $log -PassThru -WindowStyle Hidden
function WaitLine($pat, $sec) {
  $end = (Get-Date).AddSeconds($sec)
  while ((Get-Date) -lt $end) {
    if (Test-Path $log) { $m = Select-String -Path $log -Pattern $pat | Select-Object -Last 1; if ($m) { return $m.Line } }
    Start-Sleep -Milliseconds 200
  }
  return $null
}
function Rect() {
  # the console exe starts the real game process: find the one with a window
  $w = Get-Process | Where-Object { ($_.Name -like "Godot*" -or $_.Name -like "CornerKingdoms*") -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if (-not $w) { return "(no window)" }
  $r = New-Object M+RECT; [M]::GetWindowRect($w.MainWindowHandle, [ref]$r) | Out-Null
  "$($r.L),$($r.T) $($r.R - $r.L)x$($r.B - $r.T)"
}
function Drag([int]$x, [int]$y, [int]$dx, [int]$dy) {
  [M]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 300
  [M]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 200
  for ($i = 1; $i -le 20; $i++) { [M]::SetCursorPos($x + [int]($dx * $i / 20), $y + [int]($dy * $i / 20)) | Out-Null; Start-Sleep -Milliseconds 30 }
  Start-Sleep -Milliseconds 300
  [M]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 600
}
$l = WaitLine "MOVECHECK grip=" 40
if (-not $l) { "no grip line"; Get-Content $log -Tail 20; exit 1 }
$g = ($l -split "grip=")[1].Split(" ")[0].Split(",")
"before: window " + (Rect)
Drag -x ([int]$g[0]) -y ([int]$g[1]) -dx (-300) -dy (-200)
"after drag 1: window " + (Rect)
$l = WaitLine "MOVECHECK grip2=" 20
if (-not $l) { "no grip2 line"; Get-Content $log -Tail 20; exit 1 }
$g = ($l -split "grip2=")[1].Split(",")
Drag -x ([int]$g[0]) -y ([int]$g[1]) -dx 3000 -dy 3000
"after drag 2: window " + (Rect)
$p.WaitForExit(30000) | Out-Null
"after reset: (process exit code $($p.ExitCode))"
Get-Content $log | Select-String "MOVECHECK|ok |FAIL|window move check|window:"
