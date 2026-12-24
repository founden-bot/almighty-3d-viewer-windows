# store-package.ps1 <version>: out/app as an MSIX for the Microsoft Store (out/store/*.msix, unsigned: the Store signs it),
# and the same package signed with a certificate of this machine alone (out/store/test.msix), to install and test here.
param([string]$Version)
$ErrorActionPreference = 'Stop'
$kit = (Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\10.*\x64\makeappx.exe' | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1).DirectoryName
$product = Get-Content store/product.json -Raw -Encoding utf8 | ConvertFrom-Json
$layout = 'out/store/layout'
Remove-Item out/store -Recurse -Force -ErrorAction Ignore
New-Item $layout -ItemType Directory -Force | Out-Null
Copy-Item out/app/* $layout -Recurse
Copy-Item store/images $layout/images -Recurse

$manifest = Get-Content store/AppxManifest.xml -Raw -Encoding utf8
foreach ($part in 'name', 'identity', 'publisher', 'company') { $manifest = $manifest.Replace("{$part}", $product.$part) }
$manifest = $manifest.Replace('{version}', $Version)
[IO.File]::WriteAllText((Join-Path (Resolve-Path $layout) 'AppxManifest.xml'), $manifest)

# The index of the pictures' sizes. One index for all of them: a package for the Store is not split.
& "$kit\makepri.exe" createconfig /cf out/store/pri.xml /dq en-US /o | Out-Null
$pri = [xml](Get-Content out/store/pri.xml -Raw); $split = $pri.resources.SelectSingleNode('packaging'); if ($split) { $pri.resources.RemoveChild($split) | Out-Null }; $pri.Save((Join-Path (Resolve-Path out/store) 'pri.xml'))
& "$kit\makepri.exe" new /pr $layout /cf out/store/pri.xml /mn "$layout/AppxManifest.xml" /of "$layout/resources.pri" /o | Select-Object -Last 1
if ($LASTEXITCODE) { exit 1 }
$file = "out/store/Almighty-3D-Viewer-$Version.msix"
& "$kit\makeappx.exe" pack /d $layout /p $file /o | Select-Object -Last 1
if ($LASTEXITCODE) { exit 1 }

$certificate = New-SelfSignedCertificate -Type Custom -Subject $product.publisher -KeyUsage DigitalSignature -FriendlyName 'only for this machine' -CertStoreLocation Cert:\CurrentUser\My -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
Copy-Item $file out/store/test.msix
& "$kit\signtool.exe" sign /fd SHA256 /sha1 $certificate.Thumbprint out/store/test.msix | Select-Object -Last 1
if ($LASTEXITCODE) { exit 1 }
Export-Certificate -Cert $certificate -FilePath out/store/test.cer | Out-Null
"$file $((Get-Item $file).Length) bytes"
