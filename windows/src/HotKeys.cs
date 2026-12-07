using System;
using System.Collections.Generic;
using System.Windows.Forms;

namespace CaptureBatch
{
    /// A global shortcut: virtual key + RegisterHotKey modifier mask (MOD_CONTROL, MOD_ALT, MOD_SHIFT, MOD_WIN).
    /// Virtual keys do not depend on the active input language, so the shortcut works with the Korean IME too.
    sealed class HotKeySpec : IEquatable<HotKeySpec>
    {
        public readonly Keys Key;
        public readonly int Modifiers;

        public HotKeySpec(Keys key, int modifiers)
        {
            Key = key;
            Modifiers = modifiers & (Native.MOD_ALT | Native.MOD_CONTROL | Native.MOD_SHIFT | Native.MOD_WIN);
        }

        /// "Ctrl+Shift+4"
        public string Display
        {
            get
            {
                string s = "";
                if ((Modifiers & Native.MOD_CONTROL) != 0) s += "Ctrl+";
                if ((Modifiers & Native.MOD_ALT) != 0) s += "Alt+";
                if ((Modifiers & Native.MOD_SHIFT) != 0) s += "Shift+";
                if ((Modifiers & Native.MOD_WIN) != 0) s += "Win+";
                return s + KeyLabel(Key);
            }
        }

        /// At least one of Ctrl, Alt or Win, so that ordinary typing is never taken over.
        public bool HasRequiredModifier
        {
            get { return (Modifiers & (Native.MOD_CONTROL | Native.MOD_ALT | Native.MOD_WIN)) != 0; }
        }

        /// Win+Shift+S is the built-in Windows screenshot shortcut.
        public bool ConflictsWithSystemScreenshot
        {
            get { return Key == Keys.S && Modifiers == (Native.MOD_WIN | Native.MOD_SHIFT); }
        }

        public static string KeyLabel(Keys k)
        {
            if (k >= Keys.D0 && k <= Keys.D9) return ((char)('0' + (k - Keys.D0))).ToString();
            if (k >= Keys.A && k <= Keys.Z) return k.ToString();
            if (k >= Keys.NumPad0 && k <= Keys.NumPad9) return "Num " + (k - Keys.NumPad0);
            switch (k)
            {
                case Keys.OemMinus: return "-";
                case Keys.Oemplus: return "=";
                case Keys.OemOpenBrackets: return "[";
                case Keys.OemCloseBrackets: return "]";
                case Keys.OemSemicolon: return ";";
                case Keys.OemQuotes: return "'";
                case Keys.Oemcomma: return ",";
                case Keys.OemPeriod: return ".";
                case Keys.OemQuestion: return "/";
                case Keys.OemBackslash:
                case Keys.OemPipe: return "\\";
                case Keys.Oemtilde: return "`";
                case Keys.Space: return "Space";
                case Keys.Return: return "Enter";
                case Keys.Back: return "Backspace";
                case Keys.PageUp: return "PgUp";
                case Keys.PageDown: return "PgDn";
                case Keys.Insert: return "Ins";
                case Keys.Delete: return "Del";
                case Keys.PrintScreen: return "PrtSc";
                default: return k.ToString();
            }
        }

        public bool Equals(HotKeySpec other) { return other != null && other.Key == Key && other.Modifiers == Modifiers; }
        public override bool Equals(object obj) { return Equals(obj as HotKeySpec); }
        public override int GetHashCode() { return ((int)Key << 8) ^ Modifiers; }
    }

    /// Global shortcuts via RegisterHotKey: no keyboard hook, no special permission,
    /// and ordinary keys (like Ctrl+V) are never intercepted.
    sealed class HotKeyCenter : NativeWindow, IDisposable
    {
        readonly Dictionary<int, Action> actions = new Dictionary<int, Action>();
        readonly Control invoker;

        /// invoker: a UI-thread control; actions run after the hotkey message returns (they may show a modal window).
        public HotKeyCenter(Control invoker)
        {
            this.invoker = invoker;
            var cp = new CreateParams();
            cp.Parent = new IntPtr(-3);   // HWND_MESSAGE: message-only window
            CreateHandle(cp);
        }

        /// Returns false if another app already registered the same combination.
        public bool Register(HotKeySpec spec, int id, Action action)
        {
            if (!Native.RegisterHotKey(Handle, id, spec.Modifiers | Native.MOD_NOREPEAT, (int)spec.Key)) return false;
            actions[id] = action;
            return true;
        }

        public void UnregisterAll()
        {
            foreach (int id in actions.Keys) Native.UnregisterHotKey(Handle, id);
            actions.Clear();
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_HOTKEY)
            {
                Action a;
                if (actions.TryGetValue(m.WParam.ToInt32(), out a)) invoker.BeginInvoke(a);
                return;
            }
            base.WndProc(ref m);
        }

        public void Dispose()
        {
            UnregisterAll();
            DestroyHandle();
        }
    }
}
