# Real-mouse drag check of the EXPORTED game (build\CornerKingdoms.exe).
# The exe can't run test scripts, so this drives it from outside:
#   1. backs up your settings.cfg (the game will save window_pos into it)
#   2. starts the exe (it quits by itself after ~20 s), waits for its window
#   3. presses on the grip with the real mouse and drags 300 px left, 200 up
#   4. reads the real window rectangle (GetWindowRect) before and after, and
#      the window_pos the game saved
#   5. puts your settings.cfg back exactly as it was
# Don't touch the mouse while it runs.
#   powershell -ExecutionPolicy Bypass -File tests\exe_drag_check.ps1 [-Exe build\CornerKingdoms.exe]
param([string]$Exe = (Join-Path (Split-Path $PSScriptRoot -Parent) "build\CornerKingdoms.exe"))
Add-Type @"
using System; using System.Runtime.InteropServices;
public class M2 {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  public struct RECT { public int L, T, R, B; }
}
"@
$cfg = Join-Path $env:APPDATA "Godot\app_userdata\Corner Kingdoms\settings.cfg"
$backup = Join-Path $env:TEMP "ck_settings_backup.cfg"
$had = Test-Path $cfg
if ($had) { Copy-Item $cfg $backup -Force }
try {
  $scale = 1
  if ($had) { $m = Select-String -Path $cfg -Pattern '^scale=(\d)'; if ($m) { $scale = [int]$m.Matches[0].Groups[1].Value } }
  $log = Join-Path $env:TEMP "ck_exe_drag.log"
  $p = Start-Process -FilePath $Exe -ArgumentList @("--quit-after", "1500") -RedirectStandardOutput $log -PassThru
  $h = [IntPtr]::Zero
  for ($i = 0; $i -lt 50 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 200; $p.Refresh(); $h = $p.MainWindowHandle }
  Start-Sleep -Seconds 3
  $r = New-Object M2+RECT; [M2]::GetWindowRect($h, [ref]$r) | Out-Null
  "before: window at $($r.L),$($r.T) size $($r.R - $r.L)x$($r.B - $r.T) (scale $scale)"
  $gx = $r.L + 223 * $scale; $gy = $r.T + 216 * $scale
  [M2]::SetCursorPos($gx, $gy) | Out-Null; Start-Sleep -Milliseconds 300
  [M2]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 200
  for ($i = 1; $i -le 20; $i++) { [M2]::SetCursorPos($gx - [int](300 * $i / 20), $gy - [int](200 * $i / 20)) | Out-Null; Start-Sleep -Milliseconds 30 }
  Start-Sleep -Milliseconds 300
  [M2]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 800
  $r2 = New-Object M2+RECT; [M2]::GetWindowRect($h, [ref]$r2) | Out-Null
  "after drag: window at $($r2.L),$($r2.T) (moved $($r2.L - $r.L),$($r2.T - $r.T))"
  $p.WaitForExit(40000) | Out-Null
  "exit code: $($p.ExitCode)"
  $saved = Select-String -Path $cfg -Pattern '^window_pos=' -ErrorAction SilentlyContinue
  "saved by the game: $($saved.Line)"
  Get-Content $log | Select-String "window:|catalog:|map:|dungeons:|ERROR"
} finally {
  if ($had) { Copy-Item $backup $cfg -Force; "settings.cfg restored" } elseif (Test-Path $cfg) { Remove-Item $cfg; "settings.cfg removed (there was none before)" }
}
