using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CaptureBatch
{
    /// Notices the paste shortcut (Ctrl+V, Ctrl+Shift+V, Shift+Insert) in any app, so the batch can start over
    /// after it has been pasted. Reading the clipboard is no signal (Windows clipboard history and other apps
    /// read it right after every copy), but the key press is.
    ///
    /// Uses a low-level keyboard hook (no admin rights, no permission prompt). The hook only compares each key
    /// against these shortcuts; nothing is stored or logged, and every key is passed on unchanged.
    sealed class PasteWatcher : IDisposable
    {
        const int WH_KEYBOARD_LL = 13, WM_KEYDOWN = 0x0100, WM_SYSKEYDOWN = 0x0104;
        const int VK_V = 0x56, VK_INSERT = 0x2D, VK_SHIFT = 0x10, VK_CONTROL = 0x11, VK_MENU = 0x12, VK_LWIN = 0x5B, VK_RWIN = 0x5C;

        delegate IntPtr HookProc(int code, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll", SetLastError = true)]
        static extern IntPtr SetWindowsHookEx(int id, HookProc proc, IntPtr module, uint threadId);
        [DllImport("user32.dll")]
        static extern bool UnhookWindowsHookEx(IntPtr hook);
        [DllImport("user32.dll")]
        static extern IntPtr CallNextHookEx(IntPtr hook, int code, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vk);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr GetModuleHandle(string name);

        readonly HookProc proc;      // kept in a field so the GC does not collect the callback
        readonly Control invoker;
        readonly Action onPaste;
        IntPtr hook;

        /// onPaste runs on the UI thread, after the key event has been passed on.
        public PasteWatcher(Control invoker, Action onPaste)
        {
            this.invoker = invoker;
            this.onPaste = onPaste;
            proc = Callback;
            using (var module = Process.GetCurrentProcess().MainModule)
                hook = SetWindowsHookEx(WH_KEYBOARD_LL, proc, GetModuleHandle(module.ModuleName), 0);
            Log.Write(hook != IntPtr.Zero ? "paste watcher on" : "paste watcher failed: error " + Marshal.GetLastWin32Error());
        }

        static bool Down(int vk) { return GetAsyncKeyState(vk) < 0; }

        IntPtr Callback(int code, IntPtr wParam, IntPtr lParam)
        {
            if (code >= 0 && (wParam.ToInt32() == WM_KEYDOWN || wParam.ToInt32() == WM_SYSKEYDOWN))
            {
                int vk = Marshal.ReadInt32(lParam);   // KBDLLHOOKSTRUCT.vkCode
                bool ctrl = Down(VK_CONTROL), shift = Down(VK_SHIFT);
                bool other = Down(VK_MENU) || Down(VK_LWIN) || Down(VK_RWIN);
                bool paste = !other && ((vk == VK_V && ctrl) || (vk == VK_INSERT && shift && !ctrl));
                // Return from the hook right away (Windows drops slow hooks); handle the paste afterwards.
                if (paste) invoker.BeginInvoke(onPaste);
            }
            return CallNextHookEx(hook, code, wParam, lParam);
        }

        public void Dispose()
        {
            if (hook != IntPtr.Zero) UnhookWindowsHookEx(hook);
            hook = IntPtr.Zero;
        }
    }
}
