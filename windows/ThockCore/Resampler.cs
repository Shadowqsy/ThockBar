using System;

namespace ThockCore
{
    /// <summary>
    /// High-quality sample-rate conversion (windowed sinc, 64 taps), so bright, clicky recordings
    /// keep their top end like they do on macOS. Works on whole clips already in memory.
    /// </summary>
    public static class Resampler
    {
        const int Half = 32; // taps on each side

        public static float[] Convert(float[] input, int fromRate, int toRate)
        {
            if (fromRate == toRate || input.Length == 0) return input;
            int g = Gcd(fromRate, toRate);
            int up = toRate / g, down = fromRate / g;            // output i sits at input position i*down/up
            long outLength = (long)input.Length * up / down;
            // Low-pass at 95% of the lower Nyquist frequency, relative to the input rate.
            double cutoff = 0.95 * Math.Min(1.0, (double)toRate / fromRate);

            // One kernel per output phase; phases repeat every `up` outputs (147→160 for 44.1→48 kHz).
            bool table = up <= 4096;
            float[][] kernels = table ? new float[up][] : null;
            if (table) for (int p = 0; p < up; p++) kernels[p] = Kernel((double)p / up, cutoff);

            var output = new float[outLength];
            for (long i = 0; i < outLength; i++)
            {
                long pos = i * down;
                long center = pos / up;
                int phase = (int)(pos % up);
                var k = table ? kernels[phase] : Kernel((double)phase / up, cutoff);
                double sum = 0;
                long first = center - Half + 1;
                for (int j = 0; j < 2 * Half; j++)
                {
                    long idx = first + j;
                    if (idx >= 0 && idx < input.Length) sum += input[idx] * k[j];
                }
                output[i] = (float)sum;
            }
            return output;
        }

        /// <summary>Taps for input samples center-31 .. center+32 when the output falls `frac` past center.</summary>
        static float[] Kernel(double frac, double cutoff)
        {
            var k = new float[2 * Half];
            for (int j = 0; j < 2 * Half; j++)
            {
                double d = frac - (j - Half + 1);                // distance from the output point, in input samples
                double x = cutoff * d;
                double sinc = Math.Abs(x) < 1e-9 ? 1.0 : Math.Sin(Math.PI * x) / (Math.PI * x);
                double w = Math.Abs(d) >= Half ? 0 : 0.42 + 0.5 * Math.Cos(Math.PI * d / Half) + 0.08 * Math.Cos(2 * Math.PI * d / Half); // Blackman
                k[j] = (float)(cutoff * sinc * w);
            }
            return k;
        }

        static int Gcd(int a, int b) { while (b != 0) { int t = a % b; a = b; b = t; } return a; }
    }
}
