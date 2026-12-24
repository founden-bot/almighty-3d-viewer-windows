using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace Almighty3D
{
    /// <summary>The app's window around the viewer at almighty.you/open. The page asks for files with {"type":"ready"} and gets
    /// them as read-only file handles (WebView2's web file system handles), so a model is read straight from the disk and never
    /// goes through a server. The page keeps itself for the next start without internet (its service worker).</summary>
    sealed class ViewerWindow : Form
    {
        static readonly string Home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Almighty 3D Viewer");
        static string Site => (Environment.GetEnvironmentVariable("ALMIGHTY3D_SITE") ?? Program.Site).TrimEnd('/');

        readonly WebView2 view = new WebView2 { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.White };
        readonly Label words = new Label { Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleCenter, Font = new Font("Segoe UI", 11f), BackColor = Color.White, ForeColor = Color.FromArgb(70, 70, 70) };
        readonly string[] files;
        readonly string link;
        string lastFolder;
        bool pageUp;

        public ViewerWindow(string[] files, string link)
        {
            this.files = files;
            this.link = link;
            lastFolder = files.Length > 0 ? Path.GetDirectoryName(files[0]) : null;
            Text = files.Length > 0 ? Path.GetFileName(files[0]) + " - Almighty 3D Viewer" : "Almighty 3D Viewer";
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            AutoScaleMode = AutoScaleMode.Dpi;
            BackColor = Color.White;
            MinimumSize = new Size(420, 420);
            Remember.Restore(this);
            words.Text = files.Length > 0 ? "Opening " + Path.GetFileName(files[0]) + "…" : "Starting…";
            Controls.Add(words);
            Controls.Add(view);
            words.BringToFront();
            Shown += async (s, e) => await Start();
            FormClosing += (s, e) => Remember.Save(this);
        }

        async Task Start()
        {
            try
            {
                Directory.CreateDirectory(Home);
                var environment = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Home, "Browser"), new CoreWebView2EnvironmentOptions(Environment.GetEnvironmentVariable("ALMIGHTY3D_BROWSER")) { AllowSingleSignOnUsingOSPrimaryAccount = false });
                await view.EnsureCoreWebView2Async(environment);
            }
            catch (WebView2RuntimeNotFoundException)
            {
                words.Text = "This PC has no Microsoft Edge WebView2, which draws the models.\nIt is free from Microsoft: search for “WebView2 Runtime”, install it, and open the file again.";
                return;
            }
            catch (Exception e)
            {
                words.Text = "The viewer could not start.\n" + e.Message;
                return;
            }

            var core = view.CoreWebView2;
            core.Settings.AreDefaultContextMenusEnabled = false;
            core.Settings.AreDevToolsEnabled = Environment.GetEnvironmentVariable("ALMIGHTY3D_SITE") != null;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.IsZoomControlEnabled = false;
            core.Settings.UserAgent += " AlmightyWindows/" + Application.ProductVersion;
            core.DocumentTitleChanged += (s, e) => { if (!string.IsNullOrWhiteSpace(core.DocumentTitle)) Text = core.DocumentTitle; };
            core.NewWindowRequested += (s, e) => { e.Handled = true; Outside(e.Uri); };
            // A link out of the viewer opens in the browser. A payment's own way (Stripe, then a bank's page) stays in the window,
            // since only there it comes back with the pass.
            core.NavigationStarting += (s, e) => { if (e.IsUserInitiated && OnSite(core.Source) && !Ours(e.Uri)) { e.Cancel = true; Outside(e.Uri); } };
            core.NavigationCompleted += (s, e) =>
            {
                if (e.IsSuccess || pageUp) { pageUp = true; words.Visible = false; return; }
                words.Text = "The first start needs the internet, once: the viewer comes from almighty.you.\nCheck the connection, then click here to try again.";
                words.Visible = true;
            };
            core.WebMessageReceived += OnPage;
            core.DownloadStarting += OnSave;
            words.Click += (s, e) => { if (!pageUp) { words.Text = "Starting…"; core.Reload(); } };
            core.Navigate(Site + Address());
        }

        /// <summary>Where the window opens. A link from the pass email (almighty3d://claim?s=…&t=…) turns the pass on here, then
        /// comes back to the viewer.</summary>
        string Address()
        {
            if (link != null && Uri.TryCreate(link, UriKind.Absolute, out var claim) && claim.Host.Equals("claim", StringComparison.OrdinalIgnoreCase))
                return "/api/unlimited/claim" + claim.Query + (claim.Query.Length > 0 ? "&" : "?") + "to=app";
            return "/open?app=windows";
        }

        static bool OnSite(string address)
        {
            var site = new Uri(Site);
            return Uri.TryCreate(address, UriKind.Absolute, out var uri) && uri.Host == site.Host && uri.Port == site.Port;
        }

        static bool Ours(string address)
        {
            if (!Uri.TryCreate(address, UriKind.Absolute, out var uri)) return false;
            if (uri.Scheme == "about" || uri.Scheme == "blob" || uri.Scheme == "data") return true;
            if (OnSite(address))
                return uri.AbsolutePath == "/open" || uri.AbsolutePath.StartsWith("/api/", StringComparison.Ordinal);
            return uri.Host.EndsWith(".stripe.com", StringComparison.Ordinal);
        }

        static void Outside(string address)
        {
            if (!Uri.TryCreate(address, UriKind.Absolute, out var uri) || (uri.Scheme != "https" && uri.Scheme != "http" && uri.Scheme != "mailto")) return;
            try { Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true }); }
            catch (Exception e) when (e is System.ComponentModel.Win32Exception || e is InvalidOperationException) { }
        }

        async void OnPage(object sender, CoreWebView2WebMessageReceivedEventArgs e)
        {
            if (!Uri.TryCreate(e.Source, UriKind.Absolute, out var from) || from.Host != new Uri(Site).Host) return;
            if (!e.WebMessageAsJson.Contains("\"ready\"") || files.Length == 0) return;
            var core = view.CoreWebView2;
            try
            {
                var all = await Task.Run(() => files.Select(f => new Companion { Path = f, Relative = Path.GetFileName(f) })
                    .Concat(files.Length == 1 ? Companions.For(files[0]) : Enumerable.Empty<Companion>()).ToList());
                var handles = all.Select(c => (object)core.Environment.CreateWebFileSystemFileHandle(c.Path, CoreWebView2FileSystemHandlePermission.ReadOnly)).ToList();
                var json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Serialize(new Dictionary<string, object> { ["type"] = "open", ["paths"] = all.Select(c => c.Relative).ToArray(), ["models"] = files.Length });
                core.PostWebMessageAsJson(json, handles);
            }
            catch (Exception problem) when (problem is NotImplementedException || problem is InvalidCastException || problem is System.Runtime.InteropServices.COMException)
            {
                core.PostWebMessageAsJson("{\"type\":\"cannot-open\"}");
            }
        }

        /// <summary>A file the page makes is saved where the visitor says, starting in the folder the model came from.</summary>
        void OnSave(object sender, CoreWebView2DownloadStartingEventArgs e)
        {
            var name = Path.GetFileName(e.ResultFilePath);
            var ext = Path.GetExtension(name).TrimStart('.');
            var pause = e.GetDeferral();
            BeginInvoke(new Action(() =>
            {
                using (pause)
                using (var ask = new SaveFileDialog
                {
                    FileName = name, OverwritePrompt = true, AddExtension = true, DefaultExt = ext,
                    Filter = (ext.Length > 0 ? ext.ToUpperInvariant() + " file|*." + ext + "|" : "") + "All files|*.*",
                    InitialDirectory = lastFolder ?? Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                })
                {
                    var quiet = Environment.GetEnvironmentVariable("ALMIGHTY3D_SAVE");
                    if (quiet != null) { e.ResultFilePath = Path.Combine(quiet, name); return; }
                    if (ask.ShowDialog(this) != DialogResult.OK) { e.Cancel = true; return; }
                    e.ResultFilePath = ask.FileName;
                    lastFolder = Path.GetDirectoryName(ask.FileName);
                }
            }));
        }
    }

    /// <summary>The window's size and place, kept for the next start.</summary>
    static class Remember
    {
        static readonly string Where = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Almighty 3D Viewer", "window.txt");

        public static void Restore(Form form)
        {
            form.StartPosition = FormStartPosition.WindowsDefaultLocation;
            form.Size = new Size(1180, 820);
            try
            {
                var n = File.ReadAllText(Where).Split(' ').Select(int.Parse).ToArray();
                var place = new Rectangle(n[0], n[1], n[2], n[3]);
                if (place.Width < 420 || place.Height < 420 || !Screen.AllScreens.Any(s => s.WorkingArea.IntersectsWith(Rectangle.Inflate(place, -60, -60)))) return;
                form.StartPosition = FormStartPosition.Manual;
                form.Bounds = place;
                if (n[4] == 1) form.WindowState = FormWindowState.Maximized;
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException || e is FormatException || e is IndexOutOfRangeException || e is OverflowException) { }
        }

        public static void Save(Form form)
        {
            try
            {
                var b = form.WindowState == FormWindowState.Normal ? form.Bounds : form.RestoreBounds;
                Directory.CreateDirectory(Path.GetDirectoryName(Where));
                File.WriteAllText(Where, $"{b.X} {b.Y} {b.Width} {b.Height} {(form.WindowState == FormWindowState.Maximized ? 1 : 0)}");
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { }
        }
    }
}
