using System;
using System.Text;
using System.Text.RegularExpressions;

namespace ThockCore
{
    /// <summary>
    /// AAC files (.m4a) start with encoder "priming" samples (usually 2112) and end with padding.
    /// Apple's decoder skips them using the iTunSMPB tag; Windows Media Foundation doesn't, which
    /// would shift every pack timing by ~48 ms. This reads the tag so the Windows app can do the same.
    /// </summary>
    public static class Mp4Gapless
    {
        public sealed class Info
        {
            public int Delay { get; }        // priming frames at the start
            public int Padding { get; }      // padding frames at the end
            public long Frames { get; }      // real audio frames in between
            public Info(int delay, int padding, long frames) { Delay = delay; Padding = padding; Frames = frames; }
        }

        static readonly Regex Fields = new Regex(@"(?: [0-9A-Fa-f]{8}){3} [0-9A-Fa-f]{16}", RegexOptions.CultureInvariant);

        /// <summary>Finds the iTunSMPB tag (" 00000000 delay padding frames ...", hex) in an MP4 file's bytes.</summary>
        public static Info Read(byte[] file)
        {
            var marker = Encoding.ASCII.GetBytes("iTunSMPB");
            int at = IndexOf(file, marker);
            if (at < 0) return null;
            var text = Encoding.ASCII.GetString(file, at, Math.Min(400, file.Length - at));
            var m = Fields.Match(text);
            if (!m.Success) return null;
            var f = m.Value.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            var info = new Info(Convert.ToInt32(f[1], 16), Convert.ToInt32(f[2], 16), Convert.ToInt64(f[3], 16));
            return info.Frames > 0 ? info : null;
        }

        /// <summary>
        /// Given how many frames a decoder produced, the frames to skip and keep. If the decoder
        /// already left the priming out (its output is about Frames long), nothing is skipped.
        /// </summary>
        public static (long Skip, long Keep) Trim(Info info, long decodedFrames)
        {
            if (info == null) return (0, decodedFrames);
            long untrimmed = info.Delay + info.Frames + info.Padding;
            bool includesPriming = Math.Abs(decodedFrames - untrimmed) < Math.Abs(decodedFrames - info.Frames);
            if (!includesPriming) return (0, Math.Min(decodedFrames, info.Frames));
            long keep = Math.Min(info.Frames, Math.Max(0, decodedFrames - info.Delay));
            return (Math.Min(info.Delay, decodedFrames), keep);
        }

        static int IndexOf(byte[] hay, byte[] needle)
        {
            for (int i = 0; i + needle.Length <= hay.Length; i++)
            {
                int k = 0;
                while (k < needle.Length && hay[i + k] == needle[k]) k++;
                if (k == needle.Length) return i;
            }
            return -1;
        }
    }
}
