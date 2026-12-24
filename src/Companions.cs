using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace Almighty3D
{
    public sealed class Companion
    {
        public string Path;
        /// <summary>Where it stands from the model, with forward slashes, as the model's own file names it.</summary>
        public string Relative;
    }

    /// <summary>The files a model needs from beside it: a glTF's .bin, an OBJ's .mtl, pictures, a Source model's parts. A
    /// picture is taken when the model (or its .mtl) names it; everything else in the folder is left alone, so a model opened
    /// from Downloads never drags somebody's photos along.</summary>
    public static class Companions
    {
        const int MostFiles = 400;
        const long MostBytes = 400L << 20, ReadNamesUpTo = 96L << 20;

        static readonly HashSet<string> Pictures = Set("png jpg jpeg tga bmp tif tiff webp dds vtf gif hdr exr ktx2 psd sph spa");
        static readonly HashSet<string> TextureFolders = Set("textures texture tex maps materials images img sourceimages");
        /// <summary>Self-contained, so nothing beside them is looked for.</summary>
        static readonly HashSet<string> Whole = Set("glb vrm stl 3mf usdz step stp iges igs brep brp fcstd 3dm ifc gcode bgcode splat spz vox abc amf off bvh schem schematic litematic nbt mcstructure zip rar 7z unitypackage gma vpk");
        /// <summary>Files of the same name that belong to the model.</summary>
        static readonly Dictionary<string, string> SameName = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["mdl"] = "vvd vtx dx90.vtx dx80.vtx sw.vtx phy", ["ydr"] = "ytd", ["ydd"] = "ytd", ["yft"] = "ytd", ["dff"] = "txd",
            ["obj"] = "mtl", ["gltf"] = "bin", ["psk"] = "psa", ["pskx"] = "psa", ["md5mesh"] = "md5anim", ["smd"] = "qc",
        };

        static HashSet<string> Set(string words) => new HashSet<string>(words.Split(' '), StringComparer.OrdinalIgnoreCase);
        static string Ext(string path) => System.IO.Path.GetExtension(path).TrimStart('.');

        public static List<Companion> For(string model)
        {
            var found = new List<Companion>();
            var ext = Ext(model);
            var folder = System.IO.Path.GetDirectoryName(model);
            if (folder == null || Whole.Contains(ext)) return found;
            try
            {
                var taken = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { model };
                long bytes = 0;
                void Take(string path)
                {
                    if (found.Count >= MostFiles || !taken.Add(path)) return;
                    var size = new FileInfo(path).Length;
                    if (bytes + size > MostBytes) return;
                    bytes += size;
                    found.Add(new Companion { Path = path, Relative = RelativeTo(folder, path) });
                }

                var stem = System.IO.Path.GetFileNameWithoutExtension(model);
                if (SameName.TryGetValue(ext, out var parts))
                    foreach (var part in parts.Split(' '))
                    {
                        var path = System.IO.Path.Combine(folder, stem + "." + part);
                        if (File.Exists(path)) Take(path);
                    }

                var names = NamesIn(model);
                var near = Safe(() => Directory.EnumerateFiles(folder).Take(4000));
                foreach (var path in near)
                {
                    var own = Ext(path);
                    if ((own.Equals("mtl", StringComparison.OrdinalIgnoreCase) || own.Equals("bin", StringComparison.OrdinalIgnoreCase) || own.Equals("vmt", StringComparison.OrdinalIgnoreCase)) && Named(names, path)) Take(path);
                }
                foreach (var library in found.Where(c => Ext(c.Path).Equals("mtl", StringComparison.OrdinalIgnoreCase)).ToList()) names += NamesIn(library.Path);

                foreach (var path in near)
                    if (Pictures.Contains(Ext(path)) && (Named(names, path) || SharesStem(stem, path))) Take(path);

                // A folder of textures beside the model is the model's own: what it names first, then the rest while it is small.
                var folders = Safe(() => Directory.EnumerateDirectories(folder)).Concat(Up(folder)).Where(d => TextureFolders.Contains(System.IO.Path.GetFileName(d)));
                foreach (var textures in folders)
                {
                    var all = Safe(() => Directory.EnumerateFiles(textures, "*", SearchOption.AllDirectories).Take(4000)).Where(p => Pictures.Contains(Ext(p)) || Ext(p).Equals("vmt", StringComparison.OrdinalIgnoreCase)).ToList();
                    foreach (var path in all.Where(p => Named(names, p))) Take(path);
                    if (all.Count <= 80) foreach (var path in all) Take(path);
                }
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException || e is System.Security.SecurityException || e is OutOfMemoryException) { }
            return found;
        }

        static IEnumerable<string> Up(string folder)
        {
            var parent = System.IO.Path.GetDirectoryName(folder);
            return parent == null ? Enumerable.Empty<string>() : Safe(() => Directory.EnumerateDirectories(parent).Take(400));
        }

        static List<string> Safe(Func<IEnumerable<string>> read)
        {
            try { return read().ToList(); }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { return new List<string>(); }
        }

        /// <summary>Whether the model's text holds this file's name: as it is, as UTF-8 bytes (names beyond ASCII), or escaped
        /// as an address (glTF).</summary>
        static bool Named(string names, string path)
        {
            var name = System.IO.Path.GetFileName(path);
            var plain = name.ToLowerInvariant();
            if (names.IndexOf(plain, StringComparison.Ordinal) >= 0) return true;
            if (names.IndexOf(Uri.EscapeDataString(name).ToLowerInvariant(), StringComparison.Ordinal) >= 0) return true;
            return name.Any(c => c > 127) && names.IndexOf(Lower(Encoding.UTF8.GetBytes(name)), StringComparison.Ordinal) >= 0;
        }

        static bool SharesStem(string stem, string path) =>
            stem.Length >= 3 && System.IO.Path.GetFileName(path).StartsWith(stem, StringComparison.OrdinalIgnoreCase);

        /// <summary>The model's bytes as lower-case text, two-byte text included (its zero bytes are left out), to look file
        /// names up in. Empty for a file too large to read for this.</summary>
        static string NamesIn(string path)
        {
            if (new FileInfo(path).Length > ReadNamesUpTo) return "";
            byte[] bytes;
            using (var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            {
                bytes = new byte[stream.Length];
                for (int at = 0, read; at < bytes.Length && (read = stream.Read(bytes, at, bytes.Length - at)) > 0;) at += read;
            }
            return Lower(bytes);
        }

        static string Lower(byte[] bytes)
        {
            var text = new StringBuilder(bytes.Length);
            foreach (var b in bytes)
                if (b != 0) text.Append((char)(b >= 'A' && b <= 'Z' ? b + 32 : b));
            return text.ToString();
        }

        static string RelativeTo(string folder, string path)
        {
            var root = new Uri(folder.EndsWith("\\") ? folder : folder + "\\");
            return Uri.UnescapeDataString(root.MakeRelativeUri(new Uri(path)).ToString());
        }
    }
}
