# open.ps1 <aumid> <file>: opens a file with the installed app the way Explorer does when the app is the file type's default:
# through the class registered for this extension, by Windows for the Store package or by the installer (<aumid> is then "installer").
param([string]$Aumid, [string]$File)
$extension = [IO.Path]::GetExtension($File).ToLower()
if ($Aumid -eq 'installer') { $class = (Get-ItemProperty 'HKCU:\Software\Almighty 3D Viewer\Capabilities\FileAssociations' -ErrorAction Stop).$extension } else {
$family = $Aumid.Split('!')[0]; $package = Get-AppxPackage | Where-Object PackageFamilyName -eq $family
$key = "HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages\$($package.PackageFullName)\App\Capabilities\FileAssociations"
$class = (Get-ItemProperty $key -ErrorAction Stop).$extension }
if (-not $class) { "no class for $extension"; exit 1 }
Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices;
public static class Open {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Info {
    public int size; public uint mask; public IntPtr window; public string verb, file, parameters, directory; public int show; public IntPtr instance, idList;
    public string className; public IntPtr classKey; public uint hotKey; public IntPtr icon, process;
  }
  [DllImport("shell32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool ShellExecuteExW(ref Info info);
  public static string File(string file, string className) {
    var info = new Info { mask = 0x401, file = file, className = className, show = 1 }; info.size = Marshal.SizeOf(typeof(Info));
    return ShellExecuteExW(ref info) ? "handed over" : new Win32Exception(Marshal.GetLastWin32Error()).Message;
  }
}
'@
"$extension $class $([Open]::File($File, $class))"
