using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using ThockCore;

namespace ThockBar
{
    /// <summary>
    /// Plays key sounds with low latency. Sounds are prepared once per pack (decoded, levelled,
    /// split into press/release); a key press only adds a voice to the mixer. The audio device
    /// is released after 30 s without keystrokes, so an idle ThockBar uses no CPU.
    /// </summary>
    sealed class SoundEngine : IDisposable
    {
        const int Rate = 48_000;
        const int MaxVoices = 12;
        static readonly TimeSpan IdleStopAfter = TimeSpan.FromSeconds(30);

        readonly object gate = new object();
        readonly BlockingCollection<Action> work = new BlockingCollection<Action>();
        readonly Thread worker;
        readonly Random random = new Random();
        readonly Timer idleTimer;
        readonly Dictionary<string, KeyAudio> fallback = new Dictionary<string, KeyAudio>();
        SoundPack pack;
        PackSounds sounds;
        int generation;
        WasapiOut output;
        Mixer mixer;

        public volatile float Volume = 0.8f;

        public SoundEngine()
        {
            idleTimer = new Timer(_ => Post(StopOutput), null, Timeout.Infinite, Timeout.Infinite);
            // One worker thread keeps the keyboard hook instant and plays sounds in order.
            worker = new Thread(() => { foreach (var a in work.GetConsumingEnumerable()) { try { a(); } catch (Exception e) { Log.Write("audio: " + e.Message); } } })
            { IsBackground = true, Name = "ThockBar audio" };
            worker.Start();
        }

        /// <summary>Decodes a pack and builds its per-key sounds (the slow part of switching packs).</summary>
        public static (SoundPack, PackSounds) Prepare(string folder)
        {
            var pack = new SoundPack(File.ReadAllText(Path.Combine(folder, "config.json")));
            var audio = pack.AudioFiles.ToDictionary(f => f, f => AudioDecoder.DecodeMono(Path.Combine(folder, f), Rate));
            return (pack, new PackSounds(pack, audio, Rate));
        }

        /// <summary>Loads a pack in the background; `done` gets the pack name or the error (on a worker thread).</summary>
        public void Load(string folder, Action<string, Exception> done)
        {
            int gen = Interlocked.Increment(ref generation);
            ThreadPool.QueueUserWorkItem(_ =>
            {
                try
                {
                    var (p, s) = Prepare(folder);
                    lock (gate)
                    {
                        if (gen != generation) return; // a newer pack was picked meanwhile
                        pack = p; sounds = s; fallback.Clear();
                    }
                    Log.Write($"loaded pack {p.Name}: {s.Keys.Count} keys, {s.Summary}");
                    done(p.Name, null);
                }
                catch (Exception e)
                {
                    Log.Write($"failed to load pack {folder}: {e.Message}");
                    if (gen == generation) done(null, e);
                }
            });
        }

        /// <summary>How many key events reached the engine (for the smoke test; never which keys).</summary>
        public int KeyEvents;

        /// <summary>Called from the keyboard hook: queue the key's press or release sound.</summary>
        public void Play(int vk, bool extended, bool down)
        {
            Interlocked.Increment(ref KeyEvents);
            Post(() => PlayNow(KeyCodes.FromVirtualKey(vk, extended), down));
        }

        /// <summary>Mixes one key's press offline and returns the loudest output sample (smoke test).</summary>
        public float RenderTest(string code)
        {
            KeyAudio key;
            lock (gate) key = sounds?.For(code, pack);
            if (key == null) return 0;
            var m = new Mixer(44_100, 2, Rate, MaxVoices);
            m.Add(key.Press, 1f, 1f);
            var buffer = new float[44_100 * 2 / 4];
            m.Read(buffer, 0, buffer.Length);
            return buffer.Max(x => Math.Abs(x));
        }

        /// <summary>A press and release of a letter key, for previewing a pack.</summary>
        public void Preview()
        {
            Post(() => PlayNow("KeyA", true));
            ThreadPool.QueueUserWorkItem(_ => { Thread.Sleep(120); Post(() => PlayNow("KeyA", false)); });
        }

        void Post(Action a) { if (!work.IsAddingCompleted) work.Add(a); }

        void PlayNow(string code, bool down)
        {
            KeyAudio key; bool randomPitch;
            lock (gate)
            {
                if (sounds == null) return;
                randomPitch = pack.RandomPitch;
                var name = code ?? "Unknown";
                if (!sounds.Keys.TryGetValue(name, out key) && !fallback.TryGetValue(name, out key))
                {
                    key = sounds.For(name, pack);
                    fallback[name] = key;
                }
            }
            var samples = key == null ? null : (down ? key.Press : key.Release);
            if (samples == null) return;
            if (!EnsureOutput()) return;
            float pitch = randomPitch ? (float)(0.96 + random.NextDouble() * 0.08) : 1f;
            float vol = Volume * (float)(0.95 + random.NextDouble() * 0.05);
            mixer.Add(samples, pitch, vol);
            idleTimer.Change(IdleStopAfter, Timeout.InfiniteTimeSpan);
        }

        bool EnsureOutput()
        {
            if (output != null) return true;
            try
            {
                using (var devices = new MMDeviceEnumerator())
                {
                    var device = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
                    WaveFormat mix;
                    using (var client = device.AudioClient) mix = client.MixFormat;
                    mixer = new Mixer(mix.SampleRate, Math.Max(1, Math.Min(mix.Channels, 8)), Rate, MaxVoices);
                    output = new WasapiOut(device, AudioClientShareMode.Shared, true, 30);
                    output.PlaybackStopped += (s, e) =>
                    {
                        if (e.Exception != null) { Log.Write("audio device stopped: " + e.Exception.Message); Post(StopOutput); }
                    };
                    output.Init(mixer);
                    output.Play();
                }
                return true;
            }
            catch (Exception e)
            {
                Log.Write("couldn't open the audio device: " + e.Message);
                StopOutput();
                return false;
            }
        }

        /// <summary>Releases the audio device; the next keystroke reopens the current default device.</summary>
        void StopOutput()
        {
            try { output?.Stop(); } catch { }
            try { output?.Dispose(); } catch { }
            output = null;
            mixer = null;
        }

        public void Dispose()
        {
            idleTimer.Dispose();
            Post(StopOutput);
            work.CompleteAdding();
            worker.Join(1000);
        }

        /// <summary>Mixes the playing sounds into the device format (float, device rate and channels).</summary>
        sealed class Mixer : ISampleProvider
        {
            sealed class Voice { public float[] Data; public double Pos, Step; public float Volume; }

            readonly List<Voice> voices = new List<Voice>();
            readonly int channels, maxVoices;
            readonly double baseStep;
            public WaveFormat WaveFormat { get; }

            public Mixer(int deviceRate, int channels, int sourceRate, int maxVoices)
            {
                this.channels = channels;
                this.maxVoices = maxVoices;
                baseStep = (double)sourceRate / deviceRate;
                WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(deviceRate, channels);
            }

            public void Add(float[] data, float pitch, float volume)
            {
                lock (voices)
                {
                    if (voices.Count >= maxVoices) voices.RemoveAt(0);
                    voices.Add(new Voice { Data = data, Step = baseStep * pitch, Volume = volume });
                }
            }

            public int Read(float[] buffer, int offset, int count)
            {
                Array.Clear(buffer, offset, count);
                int frames = count / channels;
                lock (voices)
                {
                    for (int v = voices.Count - 1; v >= 0; v--)
                    {
                        var voice = voices[v];
                        var d = voice.Data;
                        for (int f = 0; f < frames; f++)
                        {
                            int i = (int)voice.Pos;
                            if (i + 1 >= d.Length) { voice.Pos = d.Length; break; }
                            float frac = (float)(voice.Pos - i);
                            float s = (d[i] + (d[i + 1] - d[i]) * frac) * voice.Volume;
                            int o = offset + f * channels;
                            for (int c = 0; c < channels; c++) buffer[o + c] += s;
                            voice.Pos += voice.Step;
                        }
                        if (voice.Pos + 1 >= d.Length) voices.RemoveAt(v);
                    }
                }
                for (int k = offset; k < offset + count; k++)
                {
                    if (buffer[k] > 1f) buffer[k] = 1f;
                    else if (buffer[k] < -1f) buffer[k] = -1f;
                }
                return count; // keep the stream open; silence between keystrokes
            }
        }
    }
}
