# ordinary.ps1: run by an account that is no administrator, as most people's are: installs the app from this folder, asks Windows
# for the pictures of the files in picture-files, and takes the app off again. What it finds goes to said.txt, then done.txt.
Set-Location $PSScriptRoot
$local = [Environment]::GetFolderPath('LocalApplicationData'); $env:LOCALAPPDATA = $local; $env:APPDATA = [Environment]::GetFolderPath('ApplicationData')
$env:USERPROFILE = [Environment]::GetFolderPath('UserProfile'); $env:TEMP = $env:TMP = "$local\Temp"; New-Item $env:TEMP -ItemType Directory -Force | Out-Null
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
& {
  "$env:USERPROFILE, administrator: $admin"
  $p = Start-Process ./Almighty-3D-Viewer-Setup.exe -ArgumentList '/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru; $p.WaitForExit(); $there = Test-Path "$local\Programs\Almighty 3D Viewer\Almighty3D.exe"
  "$(if ($there -and -not $admin) { 'PASS' } else { 'FAIL' })  installed without an administrator"
  # Windows draws .3mf itself until somebody chooses another app for it, as here.
  New-Item HKCU:\Software\Classes\.3mf -Force -ErrorAction Ignore | Out-Null; Set-ItemProperty HKCU:\Software\Classes\.3mf '(default)' Almighty3D.models
  & ./pictures.ps1 "$PSScriptRoot\picture-files" "$PSScriptRoot\drawn"
  $p = Start-Process "$local\Programs\Almighty 3D Viewer\unins000.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru; $p.WaitForExit(); Start-Sleep 4
  "$(if (Test-Path 'HKCU:\Software\Classes\CLSID\{8E0C5D7A-6B1F-4C39-9A52-3D41F7B0A16E}') { 'FAIL' } else { 'PASS' })  the pictures are taken off again"
} *>&1 | Out-File said.txt -Encoding utf8
'done' | Out-File done.txt
