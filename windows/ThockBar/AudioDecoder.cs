using System;
using System.Collections.Generic;
using System.IO;
using NAudio.Vorbis;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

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
            // Windows "N" editions only get with the Media Feature Pack).
            using (var r = new MediaFoundationReader(path)) return ReadAll(r.ToSampleProvider(), rate);
        }

        static float[] ReadAll(ISampleProvider source, int rate)
        {
            ISampleProvider mono = source.WaveFormat.Channels == 1 ? source : new DownmixToMono(source);
            if (mono.WaveFormat.SampleRate != rate) mono = new WdlResamplingSampleProvider(mono, rate);
            var output = new List<float>(rate * 4);
            var buffer = new float[rate];
            int n;
            while ((n = mono.Read(buffer, 0, buffer.Length)) > 0)
                for (int i = 0; i < n; i++) output.Add(buffer[i]);
            return output.ToArray();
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
