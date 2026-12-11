using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using ThockCore;
using Xunit;

// Ported from Tests/ThockCoreTests/SoundPackTests.swift so both apps behave the same.
public class SoundPackTests
{
    static SoundPack Pack(string json) => new SoundPack(json);

    [Fact]
    public void ParsesV2SinglePackWithPressAndRelease()
    {
        var p = Pack(@"{""config_version"":""2"",""id"":""x"",""name"":""Test"",""author"":""Me"",""definition_method"":""single"",
          ""audio_file"":""sound.ogg"",""options"":{""random_pitch"":true},
          ""definitions"":{""KeyA"":{""timing"":[[100,180],[180,260]]},""Space"":{""timing"":[[300,400]]},
                           ""MouseLeft"":{""timing"":[[0,10]]}}}");
        Assert.Equal("Test", p.Name);
        Assert.Equal("Me", p.Author);
        Assert.True(p.RandomPitch);
        Assert.Equal(new KeySound(new Segment("sound.ogg", 100, 180), new Segment("sound.ogg", 180, 260)), p.Keys["KeyA"]);
        Assert.Null(p.Keys["Space"].Release);
        Assert.False(p.Keys.ContainsKey("MouseLeft"));
        Assert.Equal(new[] { "sound.ogg" }, p.AudioFiles.ToArray());
    }

    [Fact]
    public void ParsesV2MultiPack()
    {
        var p = Pack(@"{""name"":""Multi"",""definition_method"":""multi"",
          ""defs"":{""KeyA"":{""audio_file"":""a.wav""},""KeyB"":{""audio_file"":""b.wav"",""timing"":[[0,50],[60,90]]}}}");
        Assert.Equal(new Segment("a.wav", 0, null), p.Keys["KeyA"].Press);
        Assert.Equal(new Segment("b.wav", 60, 90), p.Keys["KeyB"].Release);
    }

    [Fact]
    public void ParsesV1SingleAndMultiPacks()
    {
        var single = Pack(@"{""id"":""old"",""name"":""Old"",""key_define_type"":""single"",""sound"":""s.ogg"",""defines"":{""30"":[1000,120],""57"":[2000,150],""9999"":[0,1]}}");
        Assert.Equal(new Segment("s.ogg", 1000, 1120), single.Keys["KeyA"].Press);
        Assert.Equal(new Segment("s.ogg", 2000, 2150), single.Keys["Space"].Press);
        Assert.Equal(2, single.Keys.Count);

        var multi = Pack(@"{""name"":""OldMulti"",""key_define_type"":""multi"",""defines"":{""30"":""a.wav"",""31"":null,""57"":""space.wav""}}");
        Assert.Equal("a.wav", multi.Keys["KeyA"].Press.File);
        Assert.False(multi.Keys.ContainsKey("KeyS"));
        Assert.Equal("space.wav", multi.Keys["Space"].Press.File);
    }

    [Fact]
    public void UndefinedKeysFallBackToALetterSoundDeterministically()
    {
        var p = Pack(@"{""name"":""T"",""audio_file"":""s.ogg"",""definitions"":{""KeyA"":{""timing"":[[0,10]]},""KeyB"":{""timing"":[[10,20]]},""Enter"":{""timing"":[[20,30]]}}}");
        Assert.Equal(p.Keys["Enter"], p.SoundFor("Enter"));
        var f = p.SoundFor("F7");
        Assert.True(f.Equals(p.Keys["KeyA"]) || f.Equals(p.Keys["KeyB"]));
        Assert.Equal(f, p.SoundFor("F7"));
    }

    [Fact]
    public void StableHashMatchesTheMacApp()
    {
        // Swift: "F7".unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        Assert.Equal(70 * 31 + 55, SoundPack.StableHash("F7"));
    }

    [Fact]
    public void RejectsBrokenConfigs()
    {
        Assert.Throws<SoundPackException>(() => Pack("not json"));
        var none = Assert.Throws<SoundPackException>(() => Pack(@"{""name"":""E"",""audio_file"":""s.ogg"",""definitions"":{}}"));
        Assert.Contains("doesn't define any", none.Message);
        var v3 = Assert.Throws<SoundPackException>(() => Pack(@"{""config_version"":""3"",""name"":""E"",""audio_file"":""s.ogg"",""definitions"":{""KeyA"":{""timing"":[[0,1]]}}}"));
        Assert.Contains("version 3", v3.Message);
    }

    [Fact]
    public void WindowsKeysMapToPackKeyNames()
    {
        Assert.Equal("KeyA", KeyCodes.FromVirtualKey(0x41, false));
        Assert.Equal("KeyZ", KeyCodes.FromVirtualKey(0x5A, false));
        Assert.Equal("Digit0", KeyCodes.FromVirtualKey(0x30, false));
        Assert.Equal("Space", KeyCodes.FromVirtualKey(0x20, false));
        Assert.Equal("Enter", KeyCodes.FromVirtualKey(0x0D, false));
        Assert.Equal("NumpadEnter", KeyCodes.FromVirtualKey(0x0D, true));
        Assert.Equal("ShiftLeft", KeyCodes.FromVirtualKey(0xA0, false));
        Assert.Equal("ShiftRight", KeyCodes.FromVirtualKey(0xA1, false));
        Assert.Equal("F12", KeyCodes.FromVirtualKey(0x7B, false));
        Assert.Equal("Numpad7", KeyCodes.FromVirtualKey(0x67, false));
        Assert.Equal("Slash", KeyCodes.FromVirtualKey(0xBF, false));
        Assert.Equal("Backspace", KeyCodes.FromVirtualKey(0x08, false));
        // Every key the v1 table knows is reachable from some Windows key.
        var reachable = new HashSet<string>();
        for (int vk = 0; vk < 256; vk++) { reachable.Add(KeyCodes.FromVirtualKey(vk, false)); reachable.Add(KeyCodes.FromVirtualKey(vk, true)); }
        foreach (var code in KeyCodes.CodeToV1.Keys) Assert.Contains(code, reachable);
    }

    internal static string RepoRoot([CallerFilePath] string path = "") =>
        Path.GetFullPath(Path.Combine(Path.GetDirectoryName(path), "..", ".."));

    [Fact]
    public void EveryBundledPackParses()
    {
        var dir = Path.Combine(RepoRoot(), "Resources", "Packs");
        var folders = Directory.GetDirectories(dir);
        Assert.Equal(11, folders.Length);
        foreach (var folder in folders)
        {
            var pack = new SoundPack(File.ReadAllText(Path.Combine(folder, "config.json")));
            Assert.True(pack.Keys.Count >= 100, $"{folder}: only {pack.Keys.Count} keys");
            Assert.True(pack.Keys.ContainsKey("Space") && pack.Keys.ContainsKey("KeyA") && pack.Keys.ContainsKey("Enter"));
            foreach (var f in pack.AudioFiles) Assert.True(File.Exists(Path.Combine(folder, f)), $"{folder}: missing {f}");
        }
    }
}

public class ReleaseAndLoudnessTests
{
    static readonly Random Rng = new Random(1234);

    /// <summary>A decaying noise "hit" starting at `at` seconds.</summary>
    static void Hit(float[] s, double at, float level, double rate = 48_000)
    {
        int start = (int)(at * rate);
        for (int i = start; i < Math.Min(s.Length, start + (int)(0.03 * rate)); i++)
            s[i] += level * (float)(Rng.NextDouble() * 2 - 1) * (float)Math.Exp(-(i - start) / (0.005 * rate));
    }

    static float[] Clip(double seconds) => new float[(int)(seconds * 48_000)];
    static double Rms(float[] v) => Math.Sqrt(v.Sum(x => (double)x * x) / v.Length);

    [Fact]
    public void FindsTheReleaseInsideATapClip()
    {
        var clip = Clip(0.2);
        Hit(clip, 0.005, 1.0f);
        Hit(clip, 0.095, 0.4f);
        var split = ReleaseSounds.SplitPoint(clip, 48_000);
        Assert.NotNull(split);
        double ms = split.Value / 48.0;
        Assert.InRange(ms, 30, 95);
    }

    [Fact]
    public void DoesNotSplitASinglePressClip()
    {
        var clip = Clip(0.2);
        Hit(clip, 0.005, 1.0f);
        Hit(clip, 0.090, 0.05f);
        Assert.Null(ReleaseSounds.SplitPoint(clip, 48_000));
    }

    [Fact]
    public void ARingingThockIsNotCutShort()
    {
        var clip = Clip(0.1);
        for (int i = 0; i < clip.Length; i++)
        {
            double t = i / 48_000.0;
            clip[i] = (float)(Math.Exp(-t / 0.025) * (0.7 + 0.3 * Math.Sin(2 * Math.PI * 40 * t)) * Math.Sin(2 * Math.PI * 180 * t));
        }
        Assert.Null(ReleaseSounds.SplitPoint(clip, 48_000));
    }

    [Fact]
    public void AQuietReleaseInsideThePressIsStillSplitOff()
    {
        var clip = Clip(0.2);
        Hit(clip, 0.005, 1.0f);
        Hit(clip, 0.090, 0.18f);
        var (press, release) = ReleaseSounds.Separate(clip, 48_000);
        Assert.NotNull(release);
        Assert.True(press.Length / 48.0 < 90);
        Assert.Null(ReleaseSounds.SplitPoint(press, 48_000));
        Assert.Null(ReleaseSounds.SplitPoint(release, 48_000));
    }

    [Fact]
    public void StrayHitsAfterTheReleaseAreTrimmed()
    {
        var clip = Clip(0.3);
        Hit(clip, 0.005, 1.0f);
        Hit(clip, 0.090, 0.4f);
        Hit(clip, 0.200, 0.9f);
        var (press, release) = ReleaseSounds.Separate(clip, 48_000);
        Assert.NotNull(release);
        Assert.Null(ReleaseSounds.SplitPoint(release, 48_000));
        Assert.True((press.Length + release.Length) / 48.0 < 200);
    }

    [Fact]
    public void AFastTapsLoudReleaseIsSplitOff()
    {
        var clip = Clip(0.12);
        Hit(clip, 0.010, 0.9f);
        Hit(clip, 0.045, 1.0f);
        var (press, release) = ReleaseSounds.Separate(clip, 48_000);
        Assert.NotNull(release);
        Assert.True(press.Length / 48.0 < 45);
    }

    [Fact]
    public void AContactSoundBeforeTheBottomOutStaysWithThePress()
    {
        var clip = Clip(0.12);
        Hit(clip, 0.005, 0.6f);
        Hit(clip, 0.030, 1.0f);
        Assert.Null(ReleaseSounds.SplitPoint(clip, 48_000));
        var clip2 = Clip(0.12);
        Hit(clip2, 0.005, 0.45f);
        Hit(clip2, 0.043, 1.0f);
        Assert.Null(ReleaseSounds.SplitPoint(clip2, 48_000));
    }

    [Fact]
    public void DerivedReleaseIsShorterAndQuieterThanThePress()
    {
        var press = Clip(0.15);
        Hit(press, 0.002, 1.0f);
        var release = ReleaseSounds.Derive(press, 48_000);
        Assert.True(release.Length > 0 && release.Length <= (int)(0.06 * 48_000));
        double ratio = Rms(release) / Rms(press.Take(release.Length).ToArray());
        Assert.InRange(ratio, 0.2, 0.4);
    }

    [Fact]
    public void QuietAndLoudPacksEndUpEquallyLoud()
    {
        var press = Clip(0.1);
        Hit(press, 0.005, 0.3f);
        var quiet = press.Select(x => x * 0.1f).ToArray();
        var loud = press.Select(x => x * 1.5f).ToArray();
        float lq = Loudness.Strike(Loudness.Apply(Loudness.PackGain(new[] { quiet }, 48_000), quiet), 48_000);
        float ll = Loudness.Strike(Loudness.Apply(Loudness.PackGain(new[] { loud }, 48_000), loud), 48_000);
        Assert.True(Math.Abs(lq - ll) / ll < 0.05);
        Assert.True(Math.Abs(ll - Loudness.Target) / Loudness.Target < 0.05);
    }

    [Fact]
    public void NormalizingNeverClips()
    {
        var press = Clip(0.1);
        press[2000] = 0.6f;
        Hit(press, 0.005, 0.02f);
        float g = Loudness.PackGain(new[] { press }, 48_000);
        Assert.True(g > 1);
        Assert.True(Loudness.Apply(g, press).Max(x => Math.Abs(x)) <= 0.951f);
    }

    [Fact]
    public void PackSoundsGiveEveryKeyAPressAndARelease()
    {
        // Two tap clips (press + release inside) and one press-only clip.
        var audio = Clip(0.6);
        Hit(audio, 0.010, 1.0f); Hit(audio, 0.100, 0.3f);   // KeyA: 0-200 ms
        Hit(audio, 0.210, 0.9f); Hit(audio, 0.300, 0.3f);   // KeyB: 200-400 ms
        Hit(audio, 0.410, 0.8f);                             // Space: 400-600 ms, press only
        var pack = new SoundPack(@"{""name"":""T"",""audio_file"":""a.wav"",""definitions"":{
            ""KeyA"":{""timing"":[[0,200]]},""KeyB"":{""timing"":[[200,400]]},""Space"":{""timing"":[[400,600]]}}}");
        var sounds = new PackSounds(pack, new Dictionary<string, float[]> { ["a.wav"] = audio }, 48_000);
        Assert.Equal(3, sounds.Keys.Count);
        foreach (var k in sounds.Keys.Values) { Assert.NotNull(k.Press); Assert.NotNull(k.Release); }
        Assert.Contains("2 split from taps", sounds.Summary);
        Assert.Contains("1 keys borrowed", sounds.Summary);
        Assert.NotNull(sounds.For("F5", pack)); // undefined keys fall back to a letter
        Assert.True(sounds.Keys.Values.All(k => k.Press.Max(x => Math.Abs(x)) <= 0.951f));
    }
}

public class GaplessTests
{
    [Fact]
    public void ReadsTheEncoderDelayOfTheBundledAac()
    {
        var path = Path.Combine(SoundPackTests.RepoRoot(), "Resources", "Packs", "cherrymx-black-pbt", "sound.m4a");
        var info = Mp4Gapless.Read(File.ReadAllBytes(path));
        Assert.NotNull(info);
        Assert.Equal(2112, info.Delay);
        Assert.Equal(398, info.Padding);
        Assert.Equal(793138, info.Frames);
    }

    [Fact]
    public void TrimsPrimingOnlyWhenTheDecoderKeptIt()
    {
        var info = new Mp4Gapless.Info(2112, 398, 793138);
        Assert.Equal((2112L, 793138L), Mp4Gapless.Trim(info, 2112 + 793138 + 398)); // Media Foundation: priming kept
        Assert.Equal((2112L, 793138L), Mp4Gapless.Trim(info, 2112 + 793138 + 1024)); // ...with a whole extra frame
        Assert.Equal((0L, 793138L), Mp4Gapless.Trim(info, 793138));                  // already gapless
        Assert.Equal((0L, 500L), Mp4Gapless.Trim(null, 500));                       // no tag
    }

    [Fact]
    public void FilesWithoutTheTagAreLeftAlone()
    {
        Assert.Null(Mp4Gapless.Read(Encoding.ASCII.GetBytes("ftypM4A  no tag here")));
    }
}

public class ResamplerTests
{
    static float[] Sine(double hz, int rate, double seconds, float amp = 0.5f) =>
        Enumerable.Range(0, (int)(rate * seconds)).Select(i => (float)(amp * Math.Sin(2 * Math.PI * hz * i / rate))).ToArray();

    static double Rms(float[] v, int skip) { double s = 0; int n = 0; for (int i = skip; i < v.Length - skip; i++) { s += (double)v[i] * v[i]; n++; } return Math.Sqrt(s / n); }

    [Theory]
    [InlineData(1_000)]
    [InlineData(10_000)]
    [InlineData(18_000)]
    public void KeepsTheLevelOfTonesUpTo18kHz(double hz)
    {
        var x = Sine(hz, 44_100, 0.2);
        var y = Resampler.Convert(x, 44_100, 48_000);
        Assert.Equal((long)x.Length * 48_000 / 44_100, y.Length);
        double ratio = Rms(y, 200) / Rms(x, 200);
        Assert.InRange(ratio, 0.97, 1.03);
    }

    [Fact]
    public void KeepsTiming()
    {
        // A click at 100 ms stays at 100 ms.
        var x = new float[44_100 / 5];
        x[4_410] = 1f;
        var y = Resampler.Convert(x, 44_100, 48_000);
        int peak = Array.IndexOf(y, y.Max());
        Assert.InRange(peak, 4_799, 4_801);
    }

    [Fact]
    public void SameRateIsUntouched()
    {
        var x = Sine(440, 48_000, 0.01);
        Assert.Same(x, Resampler.Convert(x, 48_000, 48_000));
    }
}
