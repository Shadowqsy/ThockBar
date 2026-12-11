using System;
using System.Collections.Generic;
using System.Linq;

namespace ThockCore
{
    /// <summary>The ready-to-play press and release samples for one key (mono, at the decode rate).</summary>
    public sealed class KeyAudio
    {
        public float[] Press { get; }
        public float[] Release { get; }
        public KeyAudio(float[] press, float[] release) { Press = press; Release = release; }
    }

    /// <summary>
    /// Turns a pack plus its decoded audio into per-key press/release samples: loudness-levelled,
    /// faded, with a second hit cut off every press and a release for every key. Same logic as
    /// the macOS app's SoundEngine.decode.
    /// </summary>
    public sealed class PackSounds
    {
        public IReadOnlyDictionary<string, KeyAudio> Keys { get; }
        public float Gain { get; }
        public string Summary { get; }

        public PackSounds(SoundPack pack, IReadOnlyDictionary<string, float[]> audio, double rate)
        {
            float[] Samples(Segment seg)
            {
                if (!audio.TryGetValue(seg.File, out var all)) return null;
                int a = Math.Max(0, (int)(seg.StartMs / 1000 * rate));
                int b = Math.Min(all.Length, seg.EndMs.HasValue ? (int)(seg.EndMs.Value / 1000 * rate) : all.Length);
                if (b <= a) return null;
                var x = new float[b - a];
                Array.Copy(all, a, x, 0, b - a);
                return x;
            }

            // Even out loudness between packs: one gain per pack, from its typical press.
            var pressClips = new HashSet<Segment>(pack.Keys.Values.Select(k => k.Press))
                .Select(Samples).Where(x => x != null)
                .Select(x => ReleaseSounds.Separate(x, rate).Press).ToArray();
            float gain = Loudness.PackGain(pressClips, rate);
            Gain = gain;

            float[] MakeBuffer(float[] raw)
            {
                if (raw == null || raw.Length == 0) return null;
                var x = Loudness.Apply(gain, raw);
                // Short fades so slices never click.
                int n = x.Length, fin = Math.Min(n, 24), fout = Math.Min(n, 144);
                for (int i = 0; i < fin; i++) x[i] *= (float)i / fin;
                for (int k = 0; k < fout; k++) x[n - 1 - k] *= (float)k / fout;
                return x;
            }

            // 1. Press and release per distinct press clip. A recorded release is used as is;
            //    otherwise a release hiding inside the press clip (a recorded tap) is split out.
            var clips = new Dictionary<Segment, (float[] Press, float[] Release, float[] PressSamples)>();
            var releaseCache = new Dictionary<Segment, float[]>();
            var keys = new Dictionary<string, KeyAudio>();
            var needRelease = new List<(string Code, float[] PressSamples, float[] Press)>();
            var realReleases = new List<float[]>();
            int splitCount = 0;
            foreach (var code in pack.Keys.Keys.OrderBy(k => k, StringComparer.Ordinal))
            {
                var ks = pack.Keys[code];
                if (!clips.TryGetValue(ks.Press, out var clip))
                {
                    var x = Samples(ks.Press);
                    if (x == null) continue;
                    // Always cut a second hit off the press; it becomes the release only if the
                    // key has no recorded one (otherwise key-up would play a second release).
                    var parts = ReleaseSounds.Separate(x, rate);
                    var p = MakeBuffer(parts.Press);
                    if (p == null) continue;
                    var r = MakeBuffer(parts.Release);
                    if (parts.Release != null) splitCount++;
                    if (r != null && ks.Release == null) realReleases.Add(r);
                    clip = (p, r, parts.Press);
                    clips[ks.Press] = clip;
                }
                var release = clip.Release;
                if (ks.Release != null)
                {
                    if (releaseCache.TryGetValue(ks.Release, out var cached)) release = cached;
                    else
                    {
                        var x = Samples(ks.Release);
                        var r = x == null ? null : MakeBuffer(ReleaseSounds.TrimToFirstHit(x, rate));
                        if (r != null) { releaseCache[ks.Release] = r; realReleases.Add(r); release = r; }
                    }
                }
                if (release != null) keys[code] = new KeyAudio(clip.Press, release);
                else needRelease.Add((code, clip.PressSamples, clip.Press));
            }

            // 2. Keys still without a release borrow a real one recorded on the same keyboard;
            //    only a pack with no recorded releases at all gets ones derived from its presses.
            int derived = 0;
            foreach (var (code, pressSamples, press) in needRelease)
            {
                float[] release;
                if (realReleases.Count > 0) release = realReleases[SoundPack.StableHash(code) % realReleases.Count];
                else { release = MakeBuffer(ReleaseSounds.Derive(pressSamples, rate)); derived++; }
                keys[code] = new KeyAudio(press, release);
            }
            if (keys.Count == 0) throw SoundPackException.NoKeys();
            Keys = keys;
            Summary = $"gain {gain.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture)}x; releases: {releaseCache.Count} recorded, {splitCount} split from taps, " +
                      $"{needRelease.Count - derived} keys borrowed, {derived} derived";
        }

        /// <summary>The sounds for a key, falling back like SoundPack.SoundFor.</summary>
        public KeyAudio For(string code, SoundPack pack)
        {
            if (code != null && Keys.TryGetValue(code, out var k)) return k;
            var ks = pack.SoundFor(code ?? "Unknown");
            if (ks == null) return null;
            foreach (var kv in pack.Keys)
                if (kv.Value.Equals(ks) && Keys.TryGetValue(kv.Key, out var match)) return match;
            return null;
        }
    }
}
