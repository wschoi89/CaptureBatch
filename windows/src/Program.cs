// CaptureBatch for Windows — capture several screenshots, paste them into an AI chat with one Ctrl+V.
// No dependencies, no network, no accounts. Images and clipboard contents never leave the PC.

using System;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

namespace CaptureBatch
{
    static class Program
    {
        const string MutexName = @"Local\CaptureBatch-7d1f3a52-single-instance";
        const string ReopenEventName = @"Local\CaptureBatch-7d1f3a52-reopen";

        [STAThread]
        static void Main(string[] args)
        {
            bool startedAtLogin = args.Contains(LoginItem.StartupArg);
            bool first;
            using (var mutex = new Mutex(true, MutexName, out first))
            using (var reopen = new EventWaitHandle(false, EventResetMode.AutoReset, ReopenEventName))
            {
                if (!first)
                {
                    // Already running: ask that copy to show its guide, like reopening a Mac app.
                    if (!startedAtLogin) reopen.Set();
                    return;
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (s, e) =>
                {
                    Log.Write("error: " + e.Exception);
                    App.Alert("CaptureBatch", e.Exception.Message + "\n\n" + Text.L("로그", "Log") + ": " + Log.Path);
                };
                AppDomain.CurrentDomain.UnhandledException += (s, e) => Log.Write("fatal: " + e.ExceptionObject);

                var app = new App(startedAtLogin);
                var invoker = new Control();
                invoker.CreateControl();
                RegisteredWaitHandle wait = ThreadPool.RegisterWaitForSingleObject(reopen,
                    (state, timedOut) => invoker.BeginInvoke(new Action(app.HandleReopen)), null, -1, false);
                Application.Run(app);
                wait.Unregister(null);
                GC.KeepAlive(mutex);
            }
        }
    }
}
