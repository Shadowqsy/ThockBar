using System;
using System.Linq;

namespace ThockCore
{
    /// <summary>Evens out loudness between packs, which were recorded at very different levels.</summary>
    public static class Loudness
    {
        /// <summary>How loud a keystroke is: RMS of its first 50 ms from the onset, where the ear judges it.</summary>
        public static float Strike(float[] s, double sampleRate)
        {
            float peak = s.Length == 0 ? 0 : s.Max(x => Math.Abs(x));
            if (!(peak > 0)) return 0;
            int onset = Array.FindIndex(s, x => Math.Abs(x) >= peak * 0.1f);
            if (onset < 0) onset = 0;
            int end = Math.Min(s.Length, onset + (int)(0.050 * sampleRate));
            double sum = 0;
            for (int i = onset; i < end; i++) sum += (double)s[i] * s[i];
            return (float)Math.Sqrt(sum / Math.Max(1, end - onset));
        }

        /// <summary>
        /// Typical keystroke level the packs are brought to: -28 dBFS, where the bundled Cherry MX
        /// recordings already sit. Keystrokes peak 15-20 dB above this.
        /// </summary>
        public const float Target = 0.04f;

        /// <summary>
        /// One gain for a whole pack, so its keys keep their balance: brings the median press to
        /// Target, bounded to 1/8x-20x so a near-silent pack isn't blown up into noise.
        /// </summary>
        public static float PackGain(float[][] presses, double sampleRate)
        {
            var levels = presses.Select(p => Strike(p, sampleRate)).Where(l => l > 0).OrderBy(l => l).ToArray();
            if (levels.Length == 0) return 1;
            return Math.Min(Math.Max(Target / levels[levels.Length / 2], 0.125f), 20f);
        }

        /// <summary>
        /// Applies the pack gain to one clip. Only a clip that would then pass 0.95 is turned down
        /// to fit, so one stray loud clip can't hold the whole pack back, and nothing distorts.
        /// </summary>
        public static float[] Apply(float gain, float[] clip)
        {
            float peak = clip.Length == 0 ? 0 : clip.Max(x => Math.Abs(x));
            float g = peak * gain > 0.95f ? 0.95f / peak : gain;
            return clip.Select(x => x * g).ToArray();
        }
    }
}
