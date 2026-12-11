using System;
using System.Collections.Generic;
using System.IO;
using NAudio.Vorbis;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;
using ThockCore;

namespace ThockBar
{
    /// <summary>Decodes a pack's audio file (OGG, WAV, MP3, M4A/AAC, FLAC) to mono float samples.</summary>
    static class AudioDecoder
    {
        public static float[] DecodeMono(string path, int rate)
        {
            var ext = Path.GetExtension(path).ToLowerInvariant();
            try
            {
                switch (ext)
                {
                    case ".ogg": using (var r = new VorbisWaveReader(path)) return ReadAll(r, rate);
                    case ".wav": using (var r = new WaveFileReader(path)) return ReadAll(r.ToSampleProvider(), rate);
                    case ".mp3": using (var r = new Mp3FileReaderBase(path, wf => new AcmMp3FrameDecompressor(wf))) return ReadAll(r.ToSampleProvider(), rate);
                }
            }
            catch (Exception e) when (!(e is FileNotFoundException))
            {
                Log.Write($"decoder for {ext} failed ({e.Message}); trying Media Foundation");
            }
            // M4A/AAC, FLAC and anything else Windows can play (needs Media Foundation, which
            // Windows "N" editions only get with the Media Feature Pack). Media Foundation keeps
            // AAC's encoder priming, so trim it the way Apple's decoder does (see Mp4Gapless).
            Mp4Gapless.Info gapless = null;
            if (ext == ".m4a" || ext == ".mp4" || ext == ".m4b" || ext == ".aac")
                try { gapless = Mp4Gapless.Read(File.ReadAllBytes(path)); } catch { }
            using (var r = new MediaFoundationReader(path)) return ReadAll(r.ToSampleProvider(), rate, gapless);
        }

        static float[] ReadAll(ISampleProvider source, int rate, Mp4Gapless.Info gapless = null)
        {
            // Read the whole file at its own rate first, so priming can be trimmed sample-exactly.
            int channels = source.WaveFormat.Channels;
            var native = new List<float>(source.WaveFormat.SampleRate * channels * 4);
            var chunk = new float[source.WaveFormat.SampleRate * channels];
            int got;
            while ((got = source.Read(chunk, 0, chunk.Length)) > 0)
                for (int i = 0; i < got; i++) native.Add(chunk[i]);
            long frames = native.Count / channels;
            var (skip, keep) = Mp4Gapless.Trim(gapless, frames);
            if (skip > 0 || keep < frames)
            {
                if (gapless != null) Log.Write($"trimmed {skip} priming frames (gapless info: {gapless.Delay} delay, {gapless.Frames} frames, decoded {frames})");
                native = native.GetRange((int)(skip * channels), (int)(keep * channels));
            }
            ISampleProvider buffered = new BufferProvider(native.ToArray(), source.WaveFormat);
            ISampleProvider mono = channels == 1 ? buffered : new DownmixToMono(buffered);
            if (mono.WaveFormat.SampleRate != rate) mono = new WdlResamplingSampleProvider(mono, rate);
            var output = new List<float>(rate * 4);
            var buffer = new float[rate];
            int n;
            while ((n = mono.Read(buffer, 0, buffer.Length)) > 0)
                for (int i = 0; i < n; i++) output.Add(buffer[i]);
            return output.ToArray();
        }

        /// <summary>Plays back samples already in memory.</summary>
        sealed class BufferProvider : ISampleProvider
        {
            readonly float[] data;
            int pos;
            public WaveFormat WaveFormat { get; }
            public BufferProvider(float[] data, WaveFormat source)
            {
                this.data = data;
                WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(source.SampleRate, source.Channels);
            }
            public int Read(float[] buffer, int offset, int count)
            {
                int n = Math.Min(count, data.Length - pos);
                Array.Copy(data, pos, buffer, offset, n);
                pos += n;
                return n;
            }
        }

        /// <summary>Averages all channels into one.</summary>
        sealed class DownmixToMono : ISampleProvider
        {
            readonly ISampleProvider source;
            readonly int channels;
            float[] buffer = new float[0];
            public WaveFormat WaveFormat { get; }

            public DownmixToMono(ISampleProvider source)
            {
                this.source = source;
                channels = source.WaveFormat.Channels;
                WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(source.WaveFormat.SampleRate, 1);
            }

            public int Read(float[] dest, int offset, int count)
            {
                int need = count * channels;
                if (buffer.Length < need) buffer = new float[need];
                int got = source.Read(buffer, 0, need);
                int frames = got / channels;
                for (int f = 0; f < frames; f++)
                {
                    float sum = 0;
                    for (int c = 0; c < channels; c++) sum += buffer[f * channels + c];
                    dest[offset + f] = sum / channels;
                }
                return frames;
            }
        }
    }
}
