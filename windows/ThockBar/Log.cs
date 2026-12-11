using System;
using System.IO;

namespace ThockBar
{
    /// <summary>
    /// A small troubleshooting log (%LOCALAPPDATA%\ThockBar\ThockBar.log): startup, packs loaded,
    /// errors. It never records which keys you press.
    /// </summary>
    static class Log
    {
        static readonly object Gate = new object();
        public static string Path { get; } = System.IO.Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ThockBar", "ThockBar.log");

        public static void Write(string message)
        {
            try
            {
                lock (Gate)
                {
                    Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path));
                    var info = new FileInfo(Path);
                    if (info.Exists && info.Length > 256 * 1024) info.Delete();
                    File.AppendAllText(Path, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss}  {message}{Environment.NewLine}");
                }
            }
            catch { /* logging must never break the app */ }
        }
    }
}
