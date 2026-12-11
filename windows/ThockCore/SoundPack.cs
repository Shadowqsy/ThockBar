using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace ThockCore
{
    /// <summary>A slice of an audio file: the sound of one key going down or coming up.</summary>
    public sealed class Segment : IEquatable<Segment>
    {
        /// <summary>Audio file path, relative to the pack folder.</summary>
        public string File { get; }
        /// <summary>Start and end within the file, in milliseconds. EndMs == null means to the end of the file.</summary>
        public double StartMs { get; }
        public double? EndMs { get; }

        public Segment(string file, double startMs, double? endMs) { File = file; StartMs = startMs; EndMs = endMs; }

        public bool Equals(Segment o) => o != null && File == o.File && StartMs == o.StartMs && EndMs == o.EndMs;
        public override bool Equals(object obj) => Equals(obj as Segment);
        public override int GetHashCode() => unchecked((File.GetHashCode() * 397) ^ StartMs.GetHashCode() ^ (EndMs ?? -1).GetHashCode() * 31);
        public override string ToString() => $"{File} [{StartMs}..{EndMs?.ToString() ?? "end"}]";
    }

    public sealed class KeySound : IEquatable<KeySound>
    {
        public Segment Press { get; }
        public Segment Release { get; }
        public KeySound(Segment press, Segment release) { Press = press; Release = release; }
        public bool Equals(KeySound o) => o != null && Press.Equals(o.Press) && Equals(Release, o.Release);
        public override bool Equals(object obj) => Equals(obj as KeySound);
        public override int GetHashCode() => Press.GetHashCode() ^ (Release?.GetHashCode() ?? 0);
    }

    public sealed class SoundPackException : Exception
    {
        public SoundPackException(string message) : base(message) { }
        public static SoundPackException InvalidJson() => new SoundPackException("config.json isn't a valid sound pack config.");
        public static SoundPackException NoKeys() => new SoundPackException("The pack doesn't define any keyboard keys.");
        public static SoundPackException UnsupportedVersion(string v) => new SoundPackException($"Unsupported pack version {v}.");
    }

    /// <summary>
    /// A Mechvibes-format keyboard sound pack (config v1 or v2, "single" or "multi"),
    /// resolved to one press (and optional release) segment per key name.
    /// </summary>
    public sealed class SoundPack
    {
        public string Id { get; }
        public string Name { get; }
        public string Author { get; }
        public bool RandomPitch { get; }
        /// <summary>Keyed by KeyboardEvent.code names ("KeyA", "Space", ...).</summary>
        public IReadOnlyDictionary<string, KeySound> Keys { get; }

        /// <summary>Every audio file the pack's keys refer to.</summary>
        public ISet<string> AudioFiles =>
            new HashSet<string>(Keys.Values.SelectMany(k => k.Release == null ? new[] { k.Press.File } : new[] { k.Press.File, k.Release.File }));

        /// <summary>
        /// Sound for a key, falling back to a letter key (deterministically chosen) when the pack
        /// doesn't define it, so every key makes a sound.
        /// </summary>
        public KeySound SoundFor(string code)
        {
            if (Keys.TryGetValue(code, out var s)) return s;
            var letters = Keys.Keys.Where(k => k.StartsWith("Key", StringComparison.Ordinal)).OrderBy(k => k, StringComparer.Ordinal).ToList();
            var pool = letters.Count > 0 ? letters : Keys.Keys.OrderBy(k => k, StringComparer.Ordinal).ToList();
            if (pool.Count == 0) return null;
            return Keys[pool[StableHash(code) % pool.Count]];
        }

        /// <summary>The same string hash the macOS app uses, so both pick the same fallbacks.</summary>
        public static int StableHash(string s)
        {
            long h = 0;
            foreach (var cp in CodePoints(s)) h = (h * 31 + cp) & 0x7fffffff;
            return (int)h;
        }

        static IEnumerable<int> CodePoints(string s)
        {
            for (int i = 0; i < s.Length; i++)
            {
                if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length) { yield return char.ConvertToUtf32(s[i], s[i + 1]); i++; }
                else yield return s[i];
            }
        }

        public SoundPack(string configJson)
        {
            JObject json;
            try { json = JToken.Parse(configJson) as JObject; }
            catch (JsonException) { throw SoundPackException.InvalidJson(); }
            if (json == null) throw SoundPackException.InvalidJson();

            Id = Str(json["id"]);
            Author = Str(json["author"]) ?? Str(json["m_author"]);
            RandomPitch = (json["options"] as JObject)?["random_pitch"]?.Type == JTokenType.Boolean && (bool)json["options"]["random_pitch"];
            string version = json["config_version"] is JValue v && v.Value != null ? Convert.ToString(v.Value, CultureInfo.InvariantCulture) : null;

            var defs = (json["definitions"] ?? json["defs"]) as JObject;
            if (defs != null)
            {
                if (version != null && double.TryParse(version, NumberStyles.Float, CultureInfo.InvariantCulture, out var ver) && ver > 2)
                    throw SoundPackException.UnsupportedVersion(version);
                Name = Str(json["name"]) ?? "Untitled pack";
                Keys = ParseV2(json, defs);
            }
            else if (json["defines"] is JObject defines)
            {
                Name = Str(json["name"]) ?? "Untitled pack";
                Keys = ParseV1(json, defines);
            }
            else throw SoundPackException.InvalidJson();

            if (Keys.Count == 0) throw SoundPackException.NoKeys();
        }

        /// <summary>v2: definitions: { "KeyA": { "timing": [[start, end], [start, end]], "audio_file"?: "a.wav" } }</summary>
        static Dictionary<string, KeySound> ParseV2(JObject json, JObject defs)
        {
            var mainFile = Str(json["audio_file"]);
            var output = new Dictionary<string, KeySound>();
            foreach (var prop in defs.Properties())
            {
                var code = prop.Name;
                if (!(prop.Value is JObject def) || code.StartsWith("Mouse", StringComparison.Ordinal)) continue;
                var ownFile = Str(def["audio_file"]);
                var file = ownFile ?? mainFile;
                if (file == null) continue;
                var timing = new List<(double, double)>();
                if (def["timing"] is JArray arr)
                {
                    foreach (var pair in arr)
                    {
                        if (pair is JArray p && p.Count >= 2 && Num(p[0]) is double a && Num(p[1]) is double b && b > a) timing.Add((a, b));
                    }
                }
                switch (timing.Count)
                {
                    case 0 when ownFile != null:
                        // multi pack without timing: the key's whole file is its press sound.
                        output[code] = new KeySound(new Segment(file, 0, null), null);
                        break;
                    case 1:
                        output[code] = new KeySound(new Segment(file, timing[0].Item1, timing[0].Item2), null);
                        break;
                    case 2:
                        output[code] = new KeySound(new Segment(file, timing[0].Item1, timing[0].Item2),
                                                    new Segment(file, timing[1].Item1, timing[1].Item2));
                        break;
                    default:
                        break; // Mechvibes plays nothing for 3+ segments; skip.
                }
            }
            return output;
        }

        /// <summary>
        /// v1: key_define_type "single", sound "x.ogg", defines { "30": [startMs, durationMs] }
        /// or "multi", defines { "30": "a.wav" }. Keys are iohook keycodes.
        /// </summary>
        static Dictionary<string, KeySound> ParseV1(JObject json, JObject defines)
        {
            var v1ToCode = new Dictionary<int, string>();
            foreach (var kv in KeyCodes.CodeToV1) if (!v1ToCode.ContainsKey(kv.Value)) v1ToCode[kv.Value] = kv.Key;
            var mainFile = Str(json["sound"]);
            var output = new Dictionary<string, KeySound>();
            foreach (var prop in defines.Properties())
            {
                if (!int.TryParse(prop.Name, NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) || !v1ToCode.TryGetValue(n, out var code)) continue;
                if (prop.Value.Type == JTokenType.String)
                {
                    var file = (string)prop.Value;
                    if (!string.IsNullOrEmpty(file)) output[code] = new KeySound(new Segment(file, 0, null), null);
                }
                else if (prop.Value is JArray arr && arr.Count >= 2 && mainFile != null && Num(arr[0]) is double start && Num(arr[1]) is double dur && dur > 0)
                {
                    output[code] = new KeySound(new Segment(mainFile, start, start + dur), null);
                }
            }
            return output;
        }

        static string Str(JToken t) => t != null && t.Type == JTokenType.String ? (string)t : null;

        static double? Num(JToken t)
        {
            if (t == null) return null;
            switch (t.Type)
            {
                case JTokenType.Integer:
                case JTokenType.Float: return (double)t;
                case JTokenType.String: return double.TryParse((string)t, NumberStyles.Float, CultureInfo.InvariantCulture, out var d) ? d : (double?)null;
                default: return null;
            }
        }
    }
}
