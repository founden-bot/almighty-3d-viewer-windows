# store-package.ps1 <version>: out/app as a bundle for the Microsoft Store (out/store/*.msixbundle, unsigned: the Store signs
# it), one package for each kind of processor, and the same bundle signed with a certificate of this machine alone
# (out/store/test.msixbundle), to install and test here.
param([string]$Version)
$ErrorActionPreference = 'Stop'
$kit = (Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\10.*\x64\makeappx.exe' | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1).DirectoryName
$product = Get-Content store/product.json -Raw -Encoding utf8 | ConvertFrom-Json
Remove-Item out/store -Recurse -Force -ErrorAction Ignore
New-Item out/store/packages -ItemType Directory -Force | Out-Null
foreach ($kind in 'x64', 'arm64', 'x86') {
  $layout = "out/store/$kind"
  New-Item $layout -ItemType Directory -Force | Out-Null
  Copy-Item out/app/* $layout -Recurse
  # WebView2's own library: the one this processor needs. On Arm that is two: .NET Framework runs this app as x64 there, and
  # natively where Windows is told to.
  $needs = @("win-$kind") + $(if ($kind -eq 'arm64') { 'win-x64' })
  Get-ChildItem "$layout/runtimes" -Directory | Where-Object Name -notin $needs | Remove-Item -Recurse -Force
  Copy-Item "out/thumbnails/$kind/Almighty3D.Thumbnails.dll" $layout
  Copy-Item store/images $layout/images -Recurse
  # Whose work is inside: ours names Draco and meshoptimizer, WebView2's own text comes with its package.
  $webview = Get-ChildItem "$env:USERPROFILE/.nuget/packages/microsoft.web.webview2/*/LICENSE.txt" | Select-Object -Last 1
  [IO.File]::WriteAllText((Join-Path (Resolve-Path $layout) 'licenses.txt'), (Get-Content store/licenses.txt -Raw) + "`n--- Microsoft Edge WebView2 SDK, Microsoft ---`n`n" + (Get-Content $webview -Raw))
  $manifest = Get-Content store/AppxManifest.xml -Raw -Encoding utf8
  foreach ($part in 'name', 'identity', 'publisher', 'company') { $manifest = $manifest.Replace("{$part}", $product.$part) }
  $manifest = $manifest.Replace('{version}', $Version).Replace('{architecture}', $kind)
  [IO.File]::WriteAllText((Join-Path (Resolve-Path $layout) 'AppxManifest.xml'), $manifest)

  # The index of the pictures' sizes. One index for all of them: the pictures are not split off into packages of their own.
  & "$kit\makepri.exe" createconfig /cf out/store/pri.xml /dq en-US /o | Out-Null
  $pri = [xml](Get-Content out/store/pri.xml -Raw); $split = $pri.resources.SelectSingleNode('packaging'); if ($split) { $pri.resources.RemoveChild($split) | Out-Null }; $pri.Save((Join-Path (Resolve-Path out/store) 'pri.xml'))
  & "$kit\makepri.exe" new /pr $layout /cf out/store/pri.xml /mn "$layout/AppxManifest.xml" /of "$layout/resources.pri" /o | Select-Object -Last 1
  if ($LASTEXITCODE) { exit 1 }
  $made = & "$kit\makeappx.exe" pack /d $layout /p "out/store/packages/Almighty3D-$kind.msix" /o
  if ($LASTEXITCODE) { $made; exit 1 }
}
$file = "out/store/Almighty-3D-Viewer-$Version.msixbundle"
& "$kit\makeappx.exe" bundle /d out/store/packages /bv "$Version.0" /p $file /o | Select-Object -Last 1
if ($LASTEXITCODE) { exit 1 }

$certificate = New-SelfSignedCertificate -Type Custom -Subject $product.publisher -KeyUsage DigitalSignature -FriendlyName 'only for this machine' -CertStoreLocation Cert:\CurrentUser\My -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
Copy-Item $file out/store/test.msixbundle
& "$kit\signtool.exe" sign /fd SHA256 /sha1 $certificate.Thumbprint out/store/test.msixbundle | Select-Object -Last 1
if ($LASTEXITCODE) { exit 1 }
Export-Certificate -Cert $certificate -FilePath out/store/test.cer | Out-Null
Get-ChildItem out/store/packages, $file | ForEach-Object { "$($_.Name) $($_.Length) bytes" }
