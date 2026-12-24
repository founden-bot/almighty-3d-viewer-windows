# desktop.ps1 <width> <height>: the test machine's desktop at a size people have, where its screen allows
param([int]$Width = 1920, [int]$Height = 1080)
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class Desktop {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Mode {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string device; public short a, b, size, extra; public int fields, x, y, turn, output; public short color, duplex, yres, tt, collate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string form; public short pixels; public int bits, width, height, flags, rate, m1, m2, m3, m4, m5, m6, m7, m8;
  }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string device, int i, ref Mode m);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsW(ref Mode m, int flags);
  public static string Size(int w, int h) {
    var best = new Mode(); long area = 0; for (int i = 0; ; i++) { var m = new Mode(); m.size = (short)Marshal.SizeOf(typeof(Mode)); if (!EnumDisplaySettingsW(null, i, ref m)) break; if (m.width <= w && m.height <= h && (long)m.width * m.height >= area && m.bits == 32) { area = (long)m.width * m.height; best = m; } }
    if (area == 0) return "no other size"; return best.width + "x" + best.height + ": " + ChangeDisplaySettingsW(ref best, 0);
  }
}
'@
"desktop $([Desktop]::Size($Width, $Height))"
