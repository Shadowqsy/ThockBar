using System;
using System.Linq;

namespace ThockCore
{
    /// <summary>Gives every key a release sound, even in packs that only recorded presses.</summary>
    public static class ReleaseSounds
    {
        /// <summary>
        /// Many community packs record a quick tap as one "press" clip, so the key's real release
        /// sits inside it ~80-120 ms after the press; some clips also catch the next keystroke.
        /// Finds the first later hit and returns the sample index to cut at (the quietest point
        /// before it), or null if the clip holds a single hit.
        ///
        /// A later hit must start more than 30 ms after the main peak (a fast tap's release comes
        /// 33 ms or later; anything sooner is the same keystroke), reach 15% of it, and rise out of
        /// a dip below 40% of its level, so a sound's own decaying ring never counts as a second hit.
        ///
        /// The main hit is the first one reaching 30% of the loudest, moved to any louder hit within
        /// 30 ms of it (or within 45 ms when the first sound is a quiet contact under 65% of it).
        /// </summary>
        public static int? SplitPoint(float[] s, double sampleRate)
        {
            int w = Math.Max(1, (int)(0.003 * sampleRate)); // 3 ms envelope steps
            if (s.Length <= w * 4) return null;
            int steps = s.Length / w;
            var env = new float[steps];
            for (int st = 0; st < steps; st++)
            {
                float m = 0;
                for (int k = st * w; k < st * w + w; k++) m = Math.Max(m, Math.Abs(s[k]));
                env[st] = m;
            }
            float loudest = env.Max();
            if (!(loudest > 0)) return null;
            int peakAt = Array.IndexOf(env, loudest);
            int onset = Array.FindIndex(env, e => e >= loudest * 0.3f);
            if (onset >= 0)
                peakAt = ArgMax(env, onset, Math.Min(env.Length, onset + (int)((0.015 * sampleRate) / w) + 1));

            int sameStroke = (int)((0.030 * sampleRate) / w);
            int contactReach = (int)((0.045 * sampleRate) / w);
            int? LouderAhead(int within)
            {
                int end = Math.Min(env.Length, peakAt + within + 1);
                if (peakAt + 1 >= end) return null;
                int i = ArgMax(env, peakAt + 1, end);
                return env[i] > env[peakAt] ? i : (int?)null;
            }
            while (true)
            {
                if (LouderAhead(sameStroke) is int a) { peakAt = a; continue; }
                if (LouderAhead(contactReach) is int b && env[peakAt] < env[b] * 0.65f) { peakAt = b; continue; }
                break;
            }
            float peak = env[peakAt];
            int minGap = sameStroke + 1;
            for (int j = peakAt + minGap; j < env.Length; j++)
            {
                if (env[j] < peak * 0.15f) continue;
                int k = j - 1, quietAt = j;
                while (k > peakAt && env[k] < env[j])
                {
                    if (env[k] < env[quietAt]) quietAt = k;
                    k--;
                }
                if (quietAt < j && env[quietAt] < env[j] * 0.4f) return quietAt * w;
            }
            return null;
        }

        /// <summary>First index of the maximum in [from, to).</summary>
        static int ArgMax(float[] a, int from, int to)
        {
            int best = from;
            for (int i = from + 1; i < to; i++) if (a[i] > a[best]) best = i;
            return best;
        }

        /// <summary>
        /// Splits a press clip into its press and, if the clip holds one, the release recorded
        /// after it. Both parts keep only their first hit, so a key never sounds twice.
        /// </summary>
        public static (float[] Press, float[] Release) Separate(float[] s, double sampleRate)
        {
            if (!(SplitPoint(s, sampleRate) is int cut)) return (s, null);
            var tail = TrimToFirstHit(s.Skip(cut).ToArray(), sampleRate);
            return (s.Take(cut).ToArray(), tail.Length == 0 ? null : tail);
        }

        /// <summary>Drops anything after a clip's first hit (e.g. the next keystroke bleeding in).</summary>
        public static float[] TrimToFirstHit(float[] s, double sampleRate)
            => SplitPoint(s, sampleRate) is int cut ? s.Take(cut).ToArray() : s;

        /// <summary>
        /// Fallback for packs with no recorded releases at all: derive the upstroke from the press
        /// itself (high-passed, first 60 ms, ~0.3x the level), as a real upstroke is a softer,
        /// shorter, brighter version of the press.
        /// </summary>
        public static float[] Derive(float[] press, double sampleRate)
        {
            float peak = press.Length == 0 ? 0 : press.Max(x => Math.Abs(x));
            if (!(peak > 0)) return new float[0];
            int first = Array.FindIndex(press, x => Math.Abs(x) > peak * 0.1f);
            int onset = Math.Max(0, (first < 0 ? 0 : first) - (int)(0.001 * sampleRate));
            int length = Math.Min(press.Length - onset, (int)(0.060 * sampleRate));
            if (length <= 0) return new float[0];

            // 2nd-order high-pass at 600 Hz (RBJ).
            double w0 = 2 * Math.PI * 600 / sampleRate, alpha = Math.Sin(w0) / (2 * 0.707), c = Math.Cos(w0);
            double a0 = 1 + alpha;
            double b0 = (1 + c) / 2 / a0, b1 = -(1 + c) / a0, b2 = (1 + c) / 2 / a0;
            double a1 = -2 * c / a0, a2 = (1 - alpha) / a0;
            double x1 = 0, x2 = 0, y1 = 0, y2 = 0, inSq = 0, outSq = 0;
            var output = new double[length];
            for (int i = 0; i < length; i++)
            {
                double x = press[onset + i];
                double y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
                x2 = x1; x1 = x; y2 = y1; y1 = y;
                output[i] = y; inSq += x * x; outSq += y * y;
            }
            double pressRms = Math.Sqrt(inSq / length), outRms = Math.Sqrt(outSq / length);
            double gain = outRms > 0 ? 0.3 * pressRms / outRms : 0;
            int fade = Math.Min(length, (int)(0.015 * sampleRate));
            for (int k = 0; k < fade; k++) output[length - 1 - k] *= (double)k / fade;
            return output.Select(v => (float)(v * gain)).ToArray();
        }
    }
}
