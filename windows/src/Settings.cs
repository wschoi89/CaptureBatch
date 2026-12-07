using System;
using Microsoft.Win32;

namespace CaptureBatch
{
    /// Preferences in HKCU\Software\CaptureBatch (the Windows counterpart of UserDefaults).
    static class Settings
    {
        static readonly string KeyPath = @"Software\CaptureBatch" + Config.Profile;

        public const string AutoCopy = "autoCopy";
        public const string PathText = "pathText";
        public const string NewBatchDelay = "newBatchDelay";
        public const string CaptureKey = "captureKey";
        public const string CaptureModifiers = "captureModifiers";
        public const string NewBatchKey = "newBatchKey";
        public const string NewBatchModifiers = "newBatchModifiers";
        public const string CurrentBatchID = "currentBatchID";
        public const string LastCopiedBatchID = "lastCopiedBatchID";
        public const string LastCaptureAt = "lastCaptureAt";
        public const string OwnClipboardSequence = "ownClipboardSequence";
        public const string CopiedCount = "copiedCount";
        public const string DidShowOnboarding = "didShowOnboarding";

        static object Get(string name)
        {
            try
            {
                using (var k = Registry.CurrentUser.OpenSubKey(KeyPath))
                    return k == null ? null : k.GetValue(name);
            }
            catch { return null; }
        }

        static void Set(string name, object value, RegistryValueKind kind)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(KeyPath))
                {
                    if (value == null) k.DeleteValue(name, false);
                    else k.SetValue(name, value, kind);
                }
            }
            catch (Exception e) { Log.Write("settings: could not write " + name + ": " + e.Message); }
        }

        public static bool Has(string name) { return Get(name) != null; }

        public static int GetInt(string name, int fallback)
        {
            object v = Get(name);
            return v is int ? (int)v : fallback;
        }
        public static void SetInt(string name, int value) { Set(name, value, RegistryValueKind.DWord); }

        public static long GetLong(string name, long fallback)
        {
            object v = Get(name);
            return v is long ? (long)v : fallback;
        }
        public static void SetLong(string name, long value) { Set(name, value, RegistryValueKind.QWord); }

        public static bool GetBool(string name, bool fallback) { return GetInt(name, fallback ? 1 : 0) != 0; }
        public static void SetBool(string name, bool value) { SetInt(name, value ? 1 : 0); }

        public static string GetString(string name) { return Get(name) as string; }
        /// null deletes the value.
        public static void SetString(string name, string value) { Set(name, value, RegistryValueKind.String); }

        public static DateTime? GetTime(string name)
        {
            long ticks = GetLong(name, 0);
            return ticks > 0 ? new DateTime(ticks, DateTimeKind.Utc) : (DateTime?)null;
        }
        public static void SetTime(string name, DateTime? value)
        {
            if (value.HasValue) SetLong(name, value.Value.ToUniversalTime().Ticks);
            else Set(name, null, RegistryValueKind.QWord);
        }
    }

    /// "Open at login" via HKCU\...\Run (no admin rights needed).
    static class LoginItem
    {
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        static readonly string ValueName = "CaptureBatch" + Config.Profile;
        public const string StartupArg = "--startup";

        public static bool IsEnabled
        {
            get
            {
                try
                {
                    using (var k = Registry.CurrentUser.OpenSubKey(RunKey))
                        return k != null && k.GetValue(ValueName) != null;
                }
                catch { return false; }
            }
        }

        public static void Set(bool on)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (on) k.SetValue(ValueName, "\"" + System.Windows.Forms.Application.ExecutablePath + "\" " + StartupArg);
                    else k.DeleteValue(ValueName, false);
                }
                Log.Write("login item " + (on ? "on" : "off"));
            }
            catch (Exception e) { Log.Write("login item " + (on ? "on" : "off") + " failed: " + e.Message); }
        }

        /// If the app was moved (e.g. reinstalled elsewhere), point the entry at this copy.
        public static void RefreshPath()
        {
            if (IsEnabled) Set(true);
        }
    }
}
