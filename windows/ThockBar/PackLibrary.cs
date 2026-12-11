using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using ThockCore;

namespace ThockBar
{
    /// <summary>A sound pack the app can play: bundled with the app or imported by the user.</summary>
    sealed class PackEntry
    {
        public string Id, Name, Subtitle, Group, Folder;
        public Color Stem;
        public bool IsBundled;
    }

    static class PackLibrary
    {
        public const string DefaultId = "cherrymx-black-pbt";
        public const string ImportedGroup = "Imported";
        public static readonly string[] GroupOrder = { "Cherry MX", "Topre", "Everglide", ImportedGroup };

        /// <summary>Display info for the bundled Mechvibes recordings (CC BY 4.0), in display order.</summary>
        static readonly (string Id, string Name, string Subtitle, string Group, int Color)[] Bundled =
        {
            ("cherrymx-black-pbt", "Cherry MX Black", "Linear · PBT keycaps", "Cherry MX", 0x111111),
            ("cherrymx-black-abs", "Cherry MX Black", "Linear · ABS keycaps", "Cherry MX", 0x111111),
            ("cherrymx-red-abs", "Cherry MX Red", "Linear · ABS keycaps", "Cherry MX", 0xE0383E),
            ("cherrymx-brown-pbt", "Cherry MX Brown", "Tactile · PBT keycaps", "Cherry MX", 0x7A4A24),
            ("cherrymx-brown-abs", "Cherry MX Brown", "Tactile · ABS keycaps", "Cherry MX", 0x7A4A24),
            ("cherrymx-blue-pbt", "Cherry MX Blue", "Clicky · PBT keycaps", "Cherry MX", 0x2F80ED),
            ("cherrymx-blue-abs", "Cherry MX Blue", "Clicky · ABS keycaps", "Cherry MX", 0x2F80ED),
            ("topre-purple-hybrid-pbt", "Topre Purple Hybrid", "Electro-capacitive · PBT", "Topre", 0x7E57C2),
            ("eg-crystal-purple", "Everglide Crystal Purple", "Everglide", "Everglide", 0xB497E7),
            ("eg-oreo", "Everglide Oreo", "Everglide", "Everglide", 0x2B2B2B),
            ("eg-oreo-classic", "Everglide Oreo Classic", "Everglide", "Everglide", 0x5A5A5A),
        };

        static readonly int[] Palette = { 0xE0383E, 0x2F80ED, 0x27AE60, 0xF2994A, 0x9B51E0, 0x56CCF2, 0xEB5757, 0x6FCF97, 0xBB6BD9, 0xF2C94C };

        public static string BundledDir => Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Packs");
        public static string UserDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ThockBar", "Packs");

        static List<PackEntry> cache;
        static readonly object CacheGate = new object();

        /// <summary>Every pack, bundled first. Cached; call Invalidate after the pack folders change.</summary>
        public static List<PackEntry> All()
        {
            lock (CacheGate) return cache ?? (cache = Scan());
        }

        public static void Invalidate() { lock (CacheGate) cache = null; }

        static List<PackEntry> Scan()
        {
            var output = new List<PackEntry>();
            foreach (var b in Bundled)
            {
                var folder = Path.Combine(BundledDir, b.Id);
                if (Directory.Exists(folder))
                    output.Add(new PackEntry { Id = b.Id, Name = b.Name, Subtitle = b.Subtitle, Group = b.Group,
                                               Stem = Color.FromArgb(255, Color.FromArgb(b.Color)), Folder = folder, IsBundled = true });
            }
            if (Directory.Exists(UserDir))
            {
                foreach (var folder in Directory.GetDirectories(UserDir).OrderBy(f => Path.GetFileName(f), StringComparer.OrdinalIgnoreCase))
                {
                    try
                    {
                        var pack = new SoundPack(File.ReadAllText(Path.Combine(folder, "config.json")));
                        var name = Path.GetFileName(folder);
                        output.Add(new PackEntry { Id = "user:" + name, Name = pack.Name,
                                                   Subtitle = pack.Author != null ? "by " + pack.Author : "Imported pack",
                                                   Group = ImportedGroup, Stem = Color.FromArgb(255, Color.FromArgb(Palette[SoundPack.StableHash(name) % Palette.Length])),
                                                   Folder = folder, IsBundled = false });
                    }
                    catch { /* not a pack */ }
                }
            }
            return output;
        }

        /// <summary>
        /// Imports a Mechvibes pack from a .zip, a folder, or the pack's config.json, validates it,
        /// and copies it into the user's pack folder. Returns the new pack's id.
        /// </summary>
        public static string Import(string path)
        {
            string temp = null;
            try
            {
                string source;
                if (File.Exists(path) && path.EndsWith(".zip", StringComparison.OrdinalIgnoreCase))
                {
                    temp = Path.Combine(Path.GetTempPath(), "ThockBar-" + Guid.NewGuid().ToString("N"));
                    ExtractZip(path, temp);
                    source = temp;
                }
                else if (File.Exists(path) && Path.GetFileName(path).Equals("config.json", StringComparison.OrdinalIgnoreCase))
                    source = Path.GetDirectoryName(path);
                else if (Directory.Exists(path))
                    source = path;
                else
                    throw new InvalidOperationException("Choose a sound pack's .zip file, its folder, or its config.json.");

                // config.json may sit at the top level or one folder down.
                if (!File.Exists(Path.Combine(source, "config.json")))
                {
                    var sub = Directory.GetDirectories(source).FirstOrDefault(d => File.Exists(Path.Combine(d, "config.json")));
                    source = sub ?? throw new InvalidOperationException("No config.json found: this doesn't look like a Mechvibes sound pack.");
                }

                var pack = new SoundPack(File.ReadAllText(Path.Combine(source, "config.json")));
                var missing = pack.AudioFiles.Where(f => !File.Exists(Path.Combine(source, f))).ToList();
                if (missing.Count > 0)
                    throw new InvalidOperationException("The pack is missing its audio file " + missing[0] + ".");

                Directory.CreateDirectory(UserDir);
                var baseName = Sanitize(pack.Name);
                if (baseName.Length == 0) baseName = Sanitize(Path.GetFileName(source.TrimEnd('\\', '/')));
                if (baseName.Length == 0) baseName = "pack";
                var name = baseName;
                for (int n = 2; Directory.Exists(Path.Combine(UserDir, name)); n++) name = baseName + "-" + n;
                CopyDirectory(source, Path.Combine(UserDir, name));
                Invalidate();
                Log.Write($"imported pack \"{pack.Name}\" as {name}");
                return "user:" + name;
            }
            finally
            {
                if (temp != null) try { Directory.Delete(temp, true); } catch { }
            }
        }

        /// <summary>Deletes an imported pack. Bundled packs can't be removed.</summary>
        public static void Remove(PackEntry entry)
        {
            if (entry.IsBundled) return;
            Directory.Delete(entry.Folder, true);
            Invalidate();
        }

        static void ExtractZip(string zipPath, string dest)
        {
            var root = Path.GetFullPath(dest) + Path.DirectorySeparatorChar;
            using (var zip = ZipFile.OpenRead(zipPath))
            {
                foreach (var e in zip.Entries)
                {
                    var target = Path.GetFullPath(Path.Combine(dest, e.FullName));
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue; // skip paths escaping the folder
                    if (e.FullName.EndsWith("/") || e.FullName.EndsWith("\\")) { Directory.CreateDirectory(target); continue; }
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    e.ExtractToFile(target, true);
                }
            }
        }

        static void CopyDirectory(string from, string to)
        {
            Directory.CreateDirectory(to);
            foreach (var f in Directory.GetFiles(from)) File.Copy(f, Path.Combine(to, Path.GetFileName(f)));
            foreach (var d in Directory.GetDirectories(from)) CopyDirectory(d, Path.Combine(to, Path.GetFileName(d)));
        }

        static string Sanitize(string s)
        {
            var sb = new StringBuilder();
            foreach (var c in (s ?? "").ToLowerInvariant())
                sb.Append(c < 128 && char.IsLetterOrDigit(c) ? c : '-');
            var r = sb.ToString();
            while (r.Contains("--")) r = r.Replace("--", "-");
            r = r.Trim('-');
            return r.Length > 60 ? r.Substring(0, 60).Trim('-') : r;
        }
    }
}
