# pictures.ps1 <folder> <out folder>: asks Windows for the picture of every file in a folder, the way File Explorer does, and
# saves what it gives. A file without a picture gives only its icon, which counts as none here. -Ordinary asks with the rights of
# somebody who is no administrator: Windows leaves out what is installed for one person when an administrator's program asks.
param([string]$Folder, [string]$Out, [switch]$Ordinary)
$ErrorActionPreference = 'Stop'
if ($Ordinary) {
  Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices;
public static class Rights {
  [StructLayout(LayoutKind.Sequential)] struct Label { public IntPtr id; public int attributes; }
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool ConvertStringSidToSid(string text, out IntPtr id);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr token, int kind, ref Label label, int size);
  public static string Lower() {
    IntPtr token, id; if (!OpenProcessToken(GetCurrentProcess(), 0x88, out token) || !ConvertStringSidToSid("S-1-16-8192", out id)) return new Win32Exception().Message;
    var label = new Label { id = id, attributes = 0x20 };
    return SetTokenInformation(token, 25, ref label, Marshal.SizeOf(typeof(Label)) + 12) ? "asking as an ordinary person" : new Win32Exception().Message;
  }
}
'@
}
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Shell {
  [StructLayout(LayoutKind.Sequential)] struct Size { public int w, h; }
  [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IFactory { [PreserveSig] int GetImage(Size size, int flags, out IntPtr bitmap); }
  [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] static extern void SHCreateItemFromParsingName(string path, IntPtr context, [In] ref Guid id, [MarshalAs(UnmanagedType.Interface)] out IFactory item);
  [DllImport("gdi32.dll")] static extern int GetObject(IntPtr bitmap, int size, out Bitmap32 about);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr window);
  [DllImport("gdi32.dll")] static extern int GetDIBits(IntPtr screen, IntPtr bitmap, uint first, uint rows, byte[] to, ref Head head, uint use);
  [StructLayout(LayoutKind.Sequential)] struct Head { public int size, width, height; public short planes, bits; public int compression, length, x, y, used, important; public int colour; }
  [StructLayout(LayoutKind.Sequential)] struct Bitmap32 { public int type, width, height, stride; public short planes, bits; public IntPtr data; }
  public static string Save(string file, string to) {
    var id = new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"); IFactory item; SHCreateItemFromParsingName(file, IntPtr.Zero, ref id, out item); IntPtr made;
    int r = item.GetImage(new Size { w = 256, h = 256 }, 8, out made); if (r != 0) return "none (0x" + r.ToString("x8") + ")";
    Bitmap32 b; GetObject(made, Marshal.SizeOf(typeof(Bitmap32)), out b); long seen = 0;
    // Asked for from the top down, whichever way the bitmap itself lies.
    var head = new Head { size = 40, width = b.width, height = -b.height, planes = 1, bits = 32 }; var all = new byte[b.width * b.height * 4]; GetDIBits(GetDC(IntPtr.Zero), made, 0, (uint)b.height, all, ref head, 0);
    using (var copy = new Bitmap(b.width, b.height, PixelFormat.Format32bppPArgb)) {
      var d = copy.LockBits(new Rectangle(0, 0, b.width, b.height), ImageLockMode.WriteOnly, PixelFormat.Format32bppPArgb); int wide = b.width * 4;
      for (int y = 0; y < b.height; y++) { for (int x = 3; x < wide; x += 4) if (all[y * wide + x] > 0) seen++; Marshal.Copy(all, y * wide, d.Scan0 + y * d.Stride, wide); }
      copy.UnlockBits(d); copy.Save(to, ImageFormat.Png);
    }
    DeleteObject(made); return b.width + "x" + b.height + " drawn " + (100 * seen / Math.Max(1, b.width * b.height)) + "%";
  }
}
'@
New-Item $Out -ItemType Directory -Force | Out-Null
# Only now: compiling the two above needs the rights this gives up.
if ($Ordinary) { [Rights]::Lower() }
Get-ChildItem $Folder -File | Where-Object Extension -notin '.mtl', '.png', '.bin', '.jpg' | ForEach-Object {
  $t = [Diagnostics.Stopwatch]::StartNew(); $said = [Shell]::Save($_.FullName, (Join-Path (Resolve-Path $Out) "$($_.Name).png")); "$(if ($said -match 'drawn [1-9]') { 'PASS' } else { 'FAIL' })  picture of $($_.Name): $said in $($t.ElapsedMilliseconds) ms"
}
