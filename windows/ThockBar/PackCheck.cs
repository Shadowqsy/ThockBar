using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using ThockCore;

namespace ThockBar
{
    /// <summary>
    /// `ThockBar.exe --check-packs [report.txt]`: decodes and prepares every bundled pack exactly
    /// as the app does, without any UI, and exits non-zero if one fails. Used by CI.
    /// </summary>
    static class PackCheck
    {
        public static int Run(string reportPath, string expectedPath = null)
        {
            // Expected results from the macOS app ("id: gain 0.63x; releases: 86 recorded, 0 split
            // from taps, 0 keys borrowed, 0 derived"): both apps must prepare packs the same way.
            var expected = new Dictionary<string, Stats>();
            if (expectedPath != null)
                foreach (var line in File.ReadAllLines(expectedPath))
                {
                    int colon = line.IndexOf(':');
                    if (colon > 0 && Stats.Parse(line.Substring(colon + 1)) is Stats st) expected[line.Substring(0, colon).Trim()] = st;
                }
            var report = new StringBuilder();
            int failures = 0;
            var packs = PackLibrary.All().Where(p => p.IsBundled).ToList();
            report.AppendLine($"Checking {packs.Count} bundled packs in {PackLibrary.BundledDir}");
            if (packs.Count != 11) { failures++; report.AppendLine("FAIL expected 11 bundled packs"); }
            foreach (var entry in packs)
            {
                var sw = Stopwatch.StartNew();
                AudioDecoder.LevelReport = line => report.AppendLine($"     {entry.Id} decoded: {line}");
                try
                {
                    var (pack, sounds) = SoundEngine.Prepare(entry.Folder);
                    int missingRelease = sounds.Keys.Values.Count(k => k.Release == null);
                    if (missingRelease > 0) throw new Exception($"{missingRelease} keys without a release");
                    string verdict = "OK  ";
                    if (expected.TryGetValue(entry.Id, out var want))
                    {
                        var got = Stats.Parse(sounds.Summary);
                        var problem = want.Mismatch(got);
                        if (problem != null) { failures++; verdict = "FAIL"; report.AppendLine($"FAIL {entry.Id} differs from macOS: {problem}"); }
                    }
                    report.AppendLine($"{verdict} {entry.Id}: {sounds.Keys.Count} keys, {sounds.Summary} ({sw.ElapsedMilliseconds} ms)");
                }
                catch (Exception e)
                {
                    failures++;
                    report.AppendLine($"FAIL {entry.Id}: {e.GetType().Name}: {e.Message}");
                }
            }
            if (expectedPath != null) report.AppendLine($"Compared {expected.Count} packs with the macOS results");
            report.AppendLine(failures == 0 ? "All packs OK" : $"{failures} failure(s)");
            if (reportPath != null) File.WriteAllText(reportPath, report.ToString());
            return failures == 0 ? 0 : 1;
        }
    

        /// <summary>The numbers in a PackSounds summary line.</summary>
        sealed class Stats
        {
            public double Gain; public int Recorded, Split, Borrowed, Derived;

            public static Stats Parse(string s)
            {
                var m = System.Text.RegularExpressions.Regex.Match(s ?? "",
                    @"gain ([0-9.]+)x; releases: (\d+) recorded, (\d+) split from taps, (\d+) keys borrowed, (\d+) derived");
                if (!m.Success) return null;
                return new Stats
                {
                    Gain = double.Parse(m.Groups[1].Value, System.Globalization.CultureInfo.InvariantCulture),
                    Recorded = int.Parse(m.Groups[2].Value), Split = int.Parse(m.Groups[3].Value),
                    Borrowed = int.Parse(m.Groups[4].Value), Derived = int.Parse(m.Groups[5].Value),
                };
            }

            /// <summary>
            /// The two platforms' AAC decoders and resamplers differ very slightly, so a clip right at a
            /// threshold may land either side: allow 2 clips (or 5%) and 10% gain; anything more is a bug.
            /// </summary>
            public string Mismatch(Stats got)
            {
                if (got == null) return "no summary";
                bool Close(int a, int b) => Math.Abs(a - b) <= Math.Max(2, (int)(0.05 * Math.Max(a, b)));
                if (got.Recorded != Recorded) return $"recorded {got.Recorded} vs {Recorded}";
                if (!Close(got.Split, Split)) return $"split {got.Split} vs {Split}";
                if (!Close(got.Borrowed, Borrowed)) return $"borrowed {got.Borrowed} vs {Borrowed}";
                if (got.Derived != Derived) return $"derived {got.Derived} vs {Derived}";
                if (Math.Abs(got.Gain - Gain) > 0.10 * Gain) return $"gain {got.Gain:0.00}x vs {Gain:0.00}x";
                return null;
            }
        }
    }
}
