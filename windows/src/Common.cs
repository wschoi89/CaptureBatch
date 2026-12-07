using System;
using System.Globalization;
using System.IO;
using System.Reflection;

namespace CaptureBatch
{
    static class Config
    {
        /// Default for "Start New Batch After": a capture this long after the previous one starts a new batch.
        /// (Detecting the paste itself is not reliable: apps read the clipboard right after every copy.)
        public const int DefaultNewBatchDelay = 60;
        /// Choices offered in the menu, in seconds; 0 means never (only New Batch starts over).
        public static readonly int[] NewBatchDelayChoices = { 30, 60, 3 * 60, 5 * 60, 0 };
        /// Batch folders older than this are deleted at launch (except the current and last copied batch).
        public static readonly TimeSpan KeepBatchesFor = TimeSpan.FromHours(24);
        /// Ctrl+Shift+4 / Ctrl+Shift+0, the same keys as ⌃⇧4 / ⌃⇧0 on the Mac. Changeable in "Shortcuts…".
        public static readonly HotKeySpec DefaultCaptureHotKey = new HotKeySpec(System.Windows.Forms.Keys.D4, Native.MOD_CONTROL | Native.MOD_SHIFT);
        public static readonly HotKeySpec DefaultNewBatchHotKey = new HotKeySpec(System.Windows.Forms.Keys.D0, Native.MOD_CONTROL | Native.MOD_SHIFT);
        public const string RepoUrl = "https://github.com/wschoi89/CaptureBatch";

        /// %LOCALAPPDATA%\CaptureBatch: batches, log.
        public static readonly string DataDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CaptureBatch" + Profile);

        /// For tests only: CAPTUREBATCH_PROFILE=x keeps data and settings apart ("CaptureBatch-x").
        public static string Profile
        {
            get
            {
                string p = Environment.GetEnvironmentVariable("CAPTUREBATCH_PROFILE");
                return string.IsNullOrEmpty(p) ? "" : "-" + p;
            }
        }

        public static string AppVersion
        {
            get
            {
                var a = (AssemblyInformationalVersionAttribute)Attribute.GetCustomAttribute(
                    Assembly.GetExecutingAssembly(), typeof(AssemblyInformationalVersionAttribute));
                return a != null ? a.InformationalVersion : "?";
            }
        }

        /// "Windows 11 (10.0.22631)". Windows 11 still reports version 10.0; build 22000+ is 11.
        public static string WindowsVersion
        {
            get
            {
                var v = Environment.OSVersion.Version;
                string name = v.Major == 10 && v.Build >= 22000 ? "Windows 11" : v.Major == 10 ? "Windows 10" : "Windows";
                return string.Format("{0} ({1}.{2}.{3})", name, v.Major, v.Minor, v.Build);
            }
        }
    }

    static class Text
    {
        /// UI language: Korean if the Windows display language is Korean, otherwise English.
        public static readonly bool IsKorean = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ko";

        /// Localized string: L("한국어", "English").
        public static string L(string ko, string en) { return IsKorean ? ko : en; }

        /// "30 seconds", "1 minute", "3 minutes" / "30초", "1분", "3분".
        public static string Duration(int seconds)
        {
            if (seconds < 60) return L(seconds + "초", seconds + " seconds");
            int m = seconds / 60;
            return L(m + "분", m == 1 ? "1 minute" : m + " minutes");
        }

        public static string Images(int n)
        {
            return L(n + "장", n == 1 ? "1 image" : n + " images");
        }
    }

    /// Appends to %LOCALAPPDATA%\CaptureBatch\CaptureBatch.log (captures, clipboard writes, errors).
    static class Log
    {
        public static readonly string Path = System.IO.Path.Combine(Config.DataDir, "CaptureBatch.log");
        static readonly object gate = new object();

        public static void Write(string msg)
        {
            try
            {
                lock (gate)
                {
                    Directory.CreateDirectory(Config.DataDir);
                    var info = new FileInfo(Path);
                    // Keep the log small: start over past 1 MB.
                    if (info.Exists && info.Length > 1024 * 1024) info.Delete();
                    File.AppendAllText(Path, "[" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) + "] " + msg + Environment.NewLine);
                }
            }
            catch { }
        }
    }
}
