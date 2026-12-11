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
        public static int Run(string reportPath)
        {
            var report = new StringBuilder();
            int failures = 0;
            var packs = PackLibrary.All().Where(p => p.IsBundled).ToList();
            report.AppendLine($"Checking {packs.Count} bundled packs in {PackLibrary.BundledDir}");
            if (packs.Count != 11) { failures++; report.AppendLine("FAIL expected 11 bundled packs"); }
            foreach (var entry in packs)
            {
                var sw = Stopwatch.StartNew();
                try
                {
                    var (pack, sounds) = SoundEngine.Prepare(entry.Folder);
                    int missingRelease = sounds.Keys.Values.Count(k => k.Release == null);
                    if (missingRelease > 0) throw new Exception($"{missingRelease} keys without a release");
                    report.AppendLine($"OK   {entry.Id}: {sounds.Keys.Count} keys, {sounds.Summary} ({sw.ElapsedMilliseconds} ms)");
                }
                catch (Exception e)
                {
                    failures++;
                    report.AppendLine($"FAIL {entry.Id}: {e.GetType().Name}: {e.Message}");
                }
            }
            report.AppendLine(failures == 0 ? "All packs OK" : $"{failures} failure(s)");
            if (reportPath != null) File.WriteAllText(reportPath, report.ToString());
            return failures == 0 ? 0 : 1;
        }
    }
}
