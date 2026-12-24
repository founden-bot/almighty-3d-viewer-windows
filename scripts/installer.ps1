# installer.ps1 <version>: out/app and out/thumbnails as one installer (out/installer/Almighty-3D-Viewer-Setup.exe)
param([string]$Version)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path .).Path
$manifest = [xml](Get-Content store/AppxManifest.xml -Raw -Encoding utf8)
$lines = foreach ($group in $manifest.SelectNodes("//*[local-name()='FileTypeAssociation']")) {
  $class = "Almighty3D.$($group.Name)"
  "Root: HKCU; Subkey: ""Software\Classes\$class""; ValueType: string; ValueData: ""$($group.DisplayName)""; Flags: uninsdeletekey"
  "Root: HKCU; Subkey: ""Software\Classes\$class\DefaultIcon""; ValueType: string; ValueData: ""{app}\Almighty3D.exe,0"""
  "Root: HKCU; Subkey: ""Software\Classes\$class\shell\open\command""; ValueType: string; ValueData: """"""{app}\Almighty3D.exe"""" """"%1"""""""
  $picture = $group.SelectSingleNode("*[local-name()='ThumbnailHandler']")
  # The app's own class carries the pictures too: for .3mf, which Windows draws itself, ours come with choosing the app for it.
  if ($picture) { "Root: HKCU; Subkey: ""Software\Classes\$class\ShellEx\{{e357fccd-a995-4576-b01f-234630154e96}""; ValueType: string; ValueData: ""{{$($picture.Clsid)}""" }
  foreach ($type in $group.SelectNodes(".//*[local-name()='FileType']")) {
    $t = $type.InnerText
    "Root: HKCU; Subkey: ""Software\Almighty 3D Viewer\Capabilities\FileAssociations""; ValueType: string; ValueName: ""$t""; ValueData: ""$class"""
    "Root: HKCU; Subkey: ""Software\Classes\Applications\Almighty3D.exe\SupportedTypes""; ValueType: string; ValueName: ""$t""; ValueData: """""
    "Root: HKCU; Subkey: ""Software\Classes\$t\OpenWithProgids""; ValueType: string; ValueName: ""$class""; ValueData: """"; Flags: uninsdeletevalue uninsdeletekeyifempty"
    if ($picture) { "Root: HKCU; Subkey: ""Software\Classes\SystemFileAssociations\$t\ShellEx\{{e357fccd-a995-4576-b01f-234630154e96}""; ValueType: string; ValueData: ""{{$($picture.Clsid)}""; Flags: uninsdeletekey" }
  }
}
$webview = Get-ChildItem "$env:USERPROFILE/.nuget/packages/microsoft.web.webview2/*/LICENSE.txt" | Select-Object -Last 1
[IO.File]::WriteAllText("$root/out/licenses.txt", (Get-Content store/licenses.txt -Raw) + "`n--- Microsoft Edge WebView2 SDK, Microsoft ---`n`n" + (Get-Content $webview -Raw))
New-Item out/installer -ItemType Directory -Force | Out-Null
$iss = (Get-Content installer/setup.iss -Raw -Encoding utf8).Replace('@version@', $Version).Replace('@root@', $root).Replace('@pictures@', '8E0C5D7A-6B1F-4C39-9A52-3D41F7B0A16E').Replace('@types@', ($lines -join "`r`n"))
[IO.File]::WriteAllText("$root/out/setup.iss", $iss, (New-Object Text.UTF8Encoding $true))
$made = & "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" /Q "$root/out/setup.iss" 2>&1
if ($LASTEXITCODE) { $made; exit 1 }
Get-ChildItem out/installer | ForEach-Object { "$($_.Name) $($_.Length) bytes, sha256 $((Get-FileHash $_.FullName).Hash)" }
