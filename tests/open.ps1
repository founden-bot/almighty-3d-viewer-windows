# open.ps1 <aumid> <file>: opens a file with the installed app the way Explorer does when the app is the file type's default
param([string]$Aumid, [string]$File)
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
[ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IShellItem { }
[ComImport, Guid("b63ea76d-1f85-456f-a19c-48159efa858b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IShellItemArray { }
[ComImport, Guid("2e941141-7f97-4756-ba1d-9decde894a3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IApplicationActivationManager {
  int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string id, [MarshalAs(UnmanagedType.LPWStr)] string args, int options, out uint pid);
  int ActivateForFile([MarshalAs(UnmanagedType.LPWStr)] string id, IShellItemArray items, [MarshalAs(UnmanagedType.LPWStr)] string verb, out uint pid);
}
[ComImport, Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")] class ApplicationActivationManager { }
public static class Open {
  [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] static extern void SHCreateItemFromParsingName(string path, IntPtr ctx, ref Guid iid, out IShellItem item);
  [DllImport("shell32.dll", PreserveSig = false)] static extern void SHCreateShellItemArrayFromShellItem(IShellItem item, ref Guid iid, out IShellItemArray items);
  public static string File(string id, string path) {
    uint pid; var manager = (IApplicationActivationManager)new ApplicationActivationManager();
    if (path == "") { int a = manager.ActivateApplication(id, "", 0, out pid); return "0x" + a.ToString("x8") + " pid " + pid; }
    var a1 = typeof(IShellItem).GUID; var a2 = typeof(IShellItemArray).GUID; IShellItem item; IShellItemArray items;
    SHCreateItemFromParsingName(path, IntPtr.Zero, ref a1, out item); SHCreateShellItemArrayFromShellItem(item, ref a2, out items);
    int r = manager.ActivateForFile(id, items, "open", out pid); return "0x" + r.ToString("x8") + " pid " + pid;
  }
}
'@
[Open]::File($Aumid, $File)
