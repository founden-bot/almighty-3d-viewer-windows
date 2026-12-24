# explorer.ps1 <folder> <picture>: File Explorer's own window on a folder, at large icons, as a person sees it
param([string]$Folder, [string]$Picture)
$shell = New-Object -ComObject Shell.Application
Add-Type 'using System; using System.Runtime.InteropServices; public static class Place { [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr w, int x, int y, int a, int b, bool r); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr w); }'
Start-Process explorer.exe $Folder; $window = $null
foreach ($i in 1..60) { Start-Sleep -Milliseconds 500; $window = $shell.Windows() | Where-Object { try { $_.Document.Folder.Self.Path -eq $Folder } catch { $false } } | Select-Object -First 1; if ($window) { break } }
if (-not $window) { 'FAIL  File Explorer never opened the folder'; exit 1 }
Add-Type -AssemblyName System.Windows.Forms; $room = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $wide = [Math]::Min(1440, $room.Width); $high = [Math]::Min(900, $room.Height)
$window.Document.CurrentViewMode = 1; $window.Document.IconSize = $(if ($wide -gt 1300) { 256 } else { 176 })
[Place]::MoveWindow([IntPtr]$window.HWND, [int](($room.Width - $wide) / 2), [int](($room.Height - $high) / 2), $wide, $high, $true) | Out-Null; [Place]::SetForegroundWindow([IntPtr]$window.HWND) | Out-Null
Start-Sleep 12
& "$PSScriptRoot/screen.ps1" $Picture
$window.Quit(); 'PASS  File Explorer shown'
