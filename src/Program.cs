using System;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace Almighty3D
{
    /// <summary>One window per start: Windows starts the app once for every file somebody opens with it, and the windows
    /// share one browser profile, so a pass bought in one of them holds in all.</summary>
    static class Program
    {
        public const string Site = "https://almighty.you";

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length == 3 && args[0] == "--list-companions")
            {
                File.WriteAllLines(args[2], Companions.For(args[1]).Select(c => c.Relative));
                return 0;
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            var link = args.FirstOrDefault(a => a.StartsWith("almighty3d:", StringComparison.OrdinalIgnoreCase));
            var files = args.Where(a => a != link && File.Exists(a)).Select(Path.GetFullPath).ToArray();
            Application.Run(new ViewerWindow(files, link));
            return 0;
        }
    }
}
