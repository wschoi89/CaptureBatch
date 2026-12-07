using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32;

namespace CaptureBatch
{
    /// Flow: shortcut → area capture → after every capture the whole batch is written to the clipboard
    /// as a file list (like copying files in Explorer) → one Ctrl+V in ChatGPT / Claude / Claude Code
    /// attaches every image separately.
    sealed class App : ApplicationContext
    {
        readonly BatchStore store = new BatchStore();
        readonly Control ui = new Control();         // runs hotkey actions on the UI thread
        readonly HotKeyCenter hotKeys;
        readonly PasteWatcher pasteWatcher;
        readonly NotifyIcon tray = new NotifyIcon();
        readonly ContextMenuStrip menu = new ContextMenuStrip();
        readonly Timer expiryTimer = new Timer();
        readonly float dpiScale;
        readonly Dictionary<string, Image> thumbnails = new Dictionary<string, Image>(StringComparer.OrdinalIgnoreCase);
        ThumbnailStrip thumbnailStrip;
        ToolStripMenuItem countItem;
        Icon currentIcon;
        bool isCapturing;
        readonly List<int> hotKeyFailures = new List<int>();   // 1: capture, 2: new batch
        ShortcutForm settingsForm;
        OnboardingForm onboardingForm;

        // MARK: Settings

        public HotKeySpec CaptureHotKey
        {
            get { return LoadHotKey(Settings.CaptureKey, Settings.CaptureModifiers) ?? Config.DefaultCaptureHotKey; }
            set { SaveHotKey(value, Settings.CaptureKey, Settings.CaptureModifiers); }
        }
        public HotKeySpec NewBatchHotKey
        {
            get { return LoadHotKey(Settings.NewBatchKey, Settings.NewBatchModifiers) ?? Config.DefaultNewBatchHotKey; }
            set { SaveHotKey(value, Settings.NewBatchKey, Settings.NewBatchModifiers); }
        }
        static HotKeySpec LoadHotKey(string keyName, string modName)
        {
            if (!Settings.Has(keyName) || !Settings.Has(modName)) return null;
            return new HotKeySpec((Keys)Settings.GetInt(keyName, 0), Settings.GetInt(modName, 0));
        }
        static void SaveHotKey(HotKeySpec spec, string keyName, string modName)
        {
            Settings.SetInt(keyName, (int)spec.Key);
            Settings.SetInt(modName, spec.Modifiers);
        }

        /// Seconds: a capture this long after the previous one starts a new batch; 0 = never.
        public int NewBatchDelay
        {
            get { return Settings.GetInt(Settings.NewBatchDelay, Config.DefaultNewBatchDelay); }
            set { Settings.SetInt(Settings.NewBatchDelay, value); }
        }
        /// True if the next capture will start a new batch (the current one has timed out).
        bool NextCaptureStartsNewBatch
        {
            get
            {
                DateTime? last = store.LastCaptureAt;
                return NewBatchDelay > 0 && store.Count > 0 && last.HasValue
                    && (DateTime.UtcNow - last.Value).TotalSeconds > NewBatchDelay;
            }
        }

        /// Also put the file paths on the clipboard as text. Terminals paste text only; with the paths
        /// Claude Code attaches the images. Browsers attach the files and ignore the text.
        bool PathText
        {
            get { return Settings.GetBool(Settings.PathText, true); }
            set { Settings.SetBool(Settings.PathText, value); }
        }
        bool AutoCopy
        {
            get { return Settings.GetBool(Settings.AutoCopy, true); }
            set { Settings.SetBool(Settings.AutoCopy, value); }
        }
        /// Clipboard sequence number right after our last write; tells whether the clipboard still holds our batch.
        long OwnClipboardSequence
        {
            get { return Settings.GetLong(Settings.OwnClipboardSequence, -1); }
            set { Settings.SetLong(Settings.OwnClipboardSequence, value); }
        }
        int CopiedCount
        {
            get { return Settings.GetInt(Settings.CopiedCount, 0); }
            set { Settings.SetInt(Settings.CopiedCount, value); }
        }

        // MARK: Lifecycle

        public App(bool startedAtLogin)
        {
            ui.CreateControl();
            hotKeys = new HotKeyCenter(ui);
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) dpiScale = g.DpiX / 96f;

            store.Restore();
            store.Cleanup();
            expiryTimer.Tick += (s, e) => { expiryTimer.Stop(); ScheduleExpiry(); };
            ScheduleExpiry();

            menu.ShowImageMargin = false;
            menu.Opening += (s, e) => BuildMenu();
            tray.ContextMenuStrip = menu;
            // The menu opens on left click too, like the Mac menu bar item.
            tray.MouseUp += (s, e) =>
            {
                if (e.Button != MouseButtons.Left) return;
                MethodInfo show = typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic);
                if (show != null) show.Invoke(tray, null);
            };
            RefreshStatus();
            tray.Visible = true;
            SystemEvents.UserPreferenceChanged += OnSystemChanged;   // light / dark taskbar
            SystemEvents.DisplaySettingsChanged += OnSystemChanged;  // icon size

            RegisterHotKeys();
            pasteWatcher = new PasteWatcher(ui, OnPaste);
            LoginItem.RefreshPath();
            Log.Write("launch " + Config.AppVersion + " on " + Config.WindowsVersion + (startedAtLogin ? " (at login)" : ""));

            if (!Settings.GetBool(Settings.DidShowOnboarding, false)) ShowOnboarding();
        }

        void OnSystemChanged(object sender, EventArgs e) { ui.BeginInvoke(new Action(RefreshStatus)); }

        /// Opening the app again while it runs (Start menu, Explorer) shows the guide,
        /// since a tray app has no window and would otherwise look like it did nothing.
        public void HandleReopen() { ShowOnboarding(); }

        protected override void ExitThreadCore()
        {
            SystemEvents.UserPreferenceChanged -= OnSystemChanged;
            SystemEvents.DisplaySettingsChanged -= OnSystemChanged;
            expiryTimer.Stop();
            hotKeys.Dispose();
            pasteWatcher.Dispose();
            tray.Visible = false;
            tray.Dispose();
            if (currentIcon != null) currentIcon.Dispose();
            Log.Write("quit");
            base.ExitThreadCore();
        }

        // MARK: Hotkeys

        public void RegisterHotKeys()
        {
            hotKeys.UnregisterAll();
            hotKeyFailures.Clear();
            if (!hotKeys.Register(CaptureHotKey, 1, Capture)) hotKeyFailures.Add(1);
            if (!hotKeys.Register(NewBatchHotKey, 2, NewBatch)) hotKeyFailures.Add(2);
            Log.Write("hotkeys: capture=" + CaptureHotKey.Display + " newBatch=" + NewBatchHotKey.Display
                      + " failed=[" + string.Join(",", hotKeyFailures) + "]");
            if (onboardingForm != null) onboardingForm.RefreshContent();
        }
        public void SuspendHotKeys() { hotKeys.UnregisterAll(); }
        public bool HotKeyFailed(int id) { return hotKeyFailures.Contains(id); }

        // MARK: Windows

        public void ShowOnboarding()
        {
            if (onboardingForm == null || onboardingForm.IsDisposed) onboardingForm = new OnboardingForm(this);
            onboardingForm.RefreshContent();
            BringToFront(onboardingForm);
        }

        public void OpenShortcutSettings()
        {
            if (settingsForm == null || settingsForm.IsDisposed) settingsForm = new ShortcutForm(this);
            settingsForm.RefreshContent();
            BringToFront(settingsForm);
        }

        static void BringToFront(Form f)
        {
            if (!f.Visible) f.Show();
            if (f.WindowState == FormWindowState.Minimized) f.WindowState = FormWindowState.Normal;
            f.Activate();
            Native.SetForegroundWindow(f.Handle);
        }

        // MARK: Menu

        string CountTitle
        {
            get
            {
                int n = store.Count;
                return Text.L("현재 묶음: " + n + "장", n == 1 ? "Current batch: 1 image" : "Current batch: " + n + " images");
            }
        }

        void BuildMenu()
        {
            menu.SuspendLayout();
            var oldItems = menu.Items.Cast<ToolStripItem>().ToList();
            menu.Items.Clear();
            foreach (ToolStripItem i in oldItems) i.Dispose();   // includes the previous thumbnail strip
            thumbnailStrip = null;
            int n = store.Count;

            countItem = Info(CountTitle);
            menu.Items.Add(countItem);
            if (n > 0)
            {
                if (ClipboardIsOurs && store.LastCopiedBatchID == store.BatchID && CopiedCount == n)
                    menu.Items.Add(Info(Text.L("클립보드에 복사됨 — Ctrl+V로 붙여넣기", "On the clipboard — paste with Ctrl+V")));
                else
                    menu.Items.Add(Info(Text.L("클립보드에 없음 — \"묶음 복사\"로 다시 복사", "Not on the clipboard — use \"Copy Batch\"")));
                DateTime? last = store.LastCaptureAt;
                if (NewBatchDelay > 0 && last.HasValue)
                {
                    int left = Math.Max(0, (int)(NewBatchDelay - (DateTime.UtcNow - last.Value).TotalSeconds));
                    menu.Items.Add(Info(Text.L(left + "초 안에 캡처하면 이 묶음에 추가", "Capture within " + left + "s to add to this batch")));
                }
            }
            else if (CopiedCount > 0 && ClipboardIsOurs)
            {
                // The batch expired, but its images are still on the clipboard.
                menu.Items.Add(Info(Text.L("클립보드: 이전 묶음 " + CopiedCount + "장 — 아직 Ctrl+V로 붙여넣기 가능",
                                           "Clipboard: previous batch (" + CopiedCount + ") — still pastes with Ctrl+V")));
            }
            if (n > 0) AddThumbnails();
            foreach (int id in hotKeyFailures)
            {
                HotKeySpec spec = id == 1 ? CaptureHotKey : NewBatchHotKey;
                menu.Items.Add(Item(Text.L("⚠ " + spec.Display + " 단축키를 다른 앱이 사용 중…", "⚠ Shortcut " + spec.Display + " is used by another app…"),
                                    OpenShortcutSettings));
            }
            menu.Items.Add(new ToolStripSeparator());

            var cap = Item(isCapturing ? Text.L("캡처 중…", "Capturing…") : Text.L("캡처", "Capture"), CaptureFromMenu, CaptureHotKey);
            cap.Enabled = !isCapturing;
            cap.Font = new Font(cap.Font, FontStyle.Bold);
            menu.Items.Add(cap);
            var copy = Item(Text.L("묶음 복사", "Copy Batch"), CopyBatch);
            copy.Enabled = n > 0;
            menu.Items.Add(copy);
            menu.Items.Add(Item(Text.L("새 묶음", "New Batch"), NewBatch, NewBatchHotKey));
            var del = Item(Text.L("마지막 장 삭제", "Delete Last Image"), DeleteLast);
            del.Enabled = n > 0;
            menu.Items.Add(del);
            menu.Items.Add(Item(Text.L("폴더 열기", "Open Folder"), OpenFolder));
            menu.Items.Add(new ToolStripSeparator());

            var settings = new ToolStripMenuItem(Text.L("설정", "Settings"));
            var auto = Item(Text.L("캡처마다 자동 복사", "Copy After Every Capture"), ToggleAutoCopy);
            auto.Checked = AutoCopy;
            settings.DropDownItems.Add(auto);
            var delays = new ToolStripMenuItem(Text.L("새 묶음 시작 시간", "Start New Batch After"));
            foreach (int t in Config.NewBatchDelayChoices)
            {
                int value = t;
                var d = Item(t == 0 ? Text.L("사용 안 함 (직접 새 묶음)", "Never (only New Batch)") : Text.Duration(t), () => SetNewBatchDelay(value));
                d.Checked = t == NewBatchDelay;
                delays.DropDownItems.Add(d);
            }
            settings.DropDownItems.Add(delays);
            var pt = Item(Text.L("경로 텍스트도 복사 (터미널용)", "Also Copy Paths as Text (for Terminal)"), TogglePathText);
            pt.Checked = PathText;
            settings.DropDownItems.Add(pt);
            settings.DropDownItems.Add(new ToolStripSeparator());
            var login = Item(Text.L("Windows 시작 시 자동 실행", "Open at Login"), ToggleLoginItem);
            login.Checked = LoginItem.IsEnabled;
            settings.DropDownItems.Add(login);
            settings.DropDownItems.Add(Item(Text.L("단축키…", "Shortcuts…"), OpenShortcutSettings));
            menu.Items.Add(settings);
            menu.Items.Add(Item(Text.L("사용 방법…", "How to Use…"), ShowOnboarding));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item(Text.L("피드백 보내기…", "Send Feedback…"), () => OpenIssue("feature_request.yml")));
            menu.Items.Add(Item(Text.L("문제 신고…", "Report a Problem…"), () => OpenIssue("bug_report.yml")));
            menu.Items.Add(Item(Text.L("업데이트 확인…", "Check for Updates…"), () => OpenUrl(Config.RepoUrl + "/releases/latest")));
            menu.Items.Add(Info("CaptureBatch " + Config.AppVersion + " · " + Config.WindowsVersion));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item(Text.L("CaptureBatch 종료", "Quit CaptureBatch"), ExitThread));
            menu.ResumeLayout();
        }

        static ToolStripMenuItem Info(string title)
        {
            return new ToolStripMenuItem(title) { Enabled = false };
        }

        static ToolStripMenuItem Item(string title, Action action, HotKeySpec hotKey = null)
        {
            var i = new ToolStripMenuItem(title);
            i.Click += (s, e) => action();
            if (hotKey != null) i.ShortcutKeyDisplayString = hotKey.Display;
            return i;
        }

        // MARK: Thumbnails

        /// One row of thumbnails (click to open, ✕ to delete), updated in place while the menu stays open.
        void AddThumbnails()
        {
            menu.Items.Add(new ToolStripSeparator());
            var strip = new ThumbnailStrip(dpiScale);
            strip.OnOpen = OpenImage;
            strip.OnDelete = DeleteImage;
            strip.SetImages(store.Images.Select(Thumbnail).ToList());
            var host = new ToolStripControlHost(strip) { AutoSize = false, Size = strip.Size, Margin = Padding.Empty, Padding = Padding.Empty };
            strip.SizeChanged += (s, e) => host.Size = strip.Size;
            menu.Items.Add(host);
            thumbnailStrip = strip;
            // Drop deleted / old images from the cache.
            foreach (string key in thumbnails.Keys.Where(k => !store.Images.Contains(k, StringComparer.OrdinalIgnoreCase)).ToList())
            {
                thumbnails[key].Dispose();
                thumbnails.Remove(key);
            }
        }

        /// Scaled to fit the strip cell, cached per file. Read through a copy so the file is never locked.
        Image Thumbnail(string path)
        {
            Image t;
            if (thumbnails.TryGetValue(path, out t)) return t;
            try
            {
                using (var ms = new MemoryStream(File.ReadAllBytes(path)))
                using (var src = Image.FromStream(ms))
                {
                    Size box = ThumbnailStrip.ThumbnailPixels(dpiScale);
                    float k = Math.Min(1f, Math.Min((float)box.Width * 2 / src.Width, (float)box.Height * 2 / src.Height));
                    var bmp = new Bitmap(Math.Max(1, (int)(src.Width * k)), Math.Max(1, (int)(src.Height * k)));
                    using (var g = Graphics.FromImage(bmp))
                    {
                        g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                        g.DrawImage(src, 0, 0, bmp.Width, bmp.Height);
                    }
                    thumbnails[path] = bmp;
                    return bmp;
                }
            }
            catch (Exception e)
            {
                Log.Write("thumbnail failed for " + path + ": " + e.Message);
                return null;
            }
        }

        void ClearThumbnails()
        {
            foreach (Image i in thumbnails.Values) i.Dispose();
            thumbnails.Clear();
        }

        void OpenImage(int index)
        {
            if (index < 0 || index >= store.Count) return;
            menu.Close();
            OpenUrl(store.Images[index]);
        }

        void DeleteImage(int index)
        {
            if (index < 0 || index >= store.Count) return;
            bool wasOurs = ClipboardIsOurs;
            if (thumbnailStrip != null) thumbnailStrip.SetImages(new List<Image>());   // stop drawing the cached images
            ClearThumbnails();                       // files are renumbered
            store.Remove(index);
            Log.Write("deleted image " + (index + 1) + "; " + store.Count + " left");
            if (store.Count == 0) ClearClipboardIfOurs();
            else if (AutoCopy || wasOurs) CopyBatch();
            ScheduleExpiry();
            RefreshStatus();
            // Refresh the open menu in place.
            if (store.Count == 0)
            {
                menu.Close();
            }
            else
            {
                if (thumbnailStrip != null) thumbnailStrip.SetImages(store.Images.Select(Thumbnail).ToList());
                if (countItem != null) countItem.Text = CountTitle;
            }
        }

        void RefreshStatus()
        {
            Icon old = currentIcon;
            currentIcon = TrayIconRenderer.Render(store.Count, isCapturing);
            tray.Icon = currentIcon;
            if (old != null) old.Dispose();
            string tip = "CaptureBatch — " + Text.L("현재 묶음 " + store.Count + "장", store.Count == 1 ? "1 image" : store.Count + " images");
            tray.Text = tip.Length > 63 ? tip.Substring(0, 63) : tip;
        }

        // MARK: Capture

        /// From the menu: wait until the menu has disappeared so it is not in the frozen screenshot.
        void CaptureFromMenu()
        {
            var t = new Timer { Interval = 250 };
            t.Tick += (s, e) => { t.Stop(); t.Dispose(); Capture(); };
            t.Start();
        }

        public void Capture()
        {
            if (isCapturing) return;
            menu.Close();
            IntPtr previous = Native.GetForegroundWindow();
            isCapturing = true;
            RefreshStatus();
            Bitmap image = null;
            try
            {
                image = CaptureOverlay.Run();
            }
            catch (Exception e)
            {
                Log.Write("capture failed: " + e);
                Alert(Text.L("캡처에 실패했습니다", "Capture failed"), e.Message + "\n\n" + Text.L("로그", "Log") + ": " + Log.Path);
            }
            finally
            {
                isCapturing = false;
            }
            // Give focus back to the app the user was in (the chat window, usually).
            if (previous != IntPtr.Zero) Native.SetForegroundWindow(previous);
            if (image == null)
            {
                Log.Write("capture: cancelled");   // Esc leaves the batch unchanged
                RefreshStatus();
                return;
            }
            using (image) FinishCapture(image);
            RefreshStatus();
        }

        void FinishCapture(Bitmap image)
        {
            if (store.Count > 0 && NextCaptureStartsNewBatch)
            {
                Log.Write("new batch: more than " + NewBatchDelay + "s since last capture");
                NewBatch();
            }
            try
            {
                store.Add(image);
            }
            catch (Exception e)
            {
                Log.Write("could not save capture: " + e.Message);
                Alert(Text.L("캡처 파일을 저장하지 못했습니다", "Could not save the capture"), e.Message);
                return;
            }
            Log.Write("capture: " + image.Width + "x" + image.Height + " → " + store.Images[store.Count - 1]);
            if (AutoCopy) CopyBatch();
            ScheduleExpiry();
        }

        // MARK: Clipboard

        /// All paths separated by spaces; a path with spaces (e.g. a user name with a space) is quoted.
        string PathTextValue
        {
            get { return string.Join(" ", store.Images.Select(p => p.Contains(" ") ? "\"" + p + "\"" : p)); }
        }

        void CopyBatch()
        {
            if (store.Count == 0) return;
            var data = new DataObject();
            // A file list (CF_HDROP), the same thing Explorer puts there when you copy several files.
            var files = new StringCollection();
            files.AddRange(store.Images.ToArray());
            data.SetFileDropList(files);
            data.SetData("Preferred DropEffect", new MemoryStream(BitConverter.GetBytes(1)));   // DROPEFFECT_COPY
            if (PathText) data.SetText(PathTextValue, TextDataFormat.UnicodeText);
            bool ok = true;
            try
            {
                Clipboard.SetDataObject(data, true, 10, 100);
            }
            catch (ExternalException e)
            {
                ok = false;
                Log.Write("clipboard write failed: " + e.Message);
            }
            OwnClipboardSequence = Native.GetClipboardSequenceNumber();
            CopiedCount = ok ? store.Count : 0;
            store.LastCopiedBatchID = store.BatchID;
            Log.Write("clipboard: ok=" + ok + " images=" + store.Count + " pathText=" + PathText);
            if (!ok)
                Alert(Text.L("클립보드에 쓰지 못했습니다", "Could not write to the clipboard"),
                      Text.L("다른 앱이 클립보드를 사용 중입니다. 다시 시도해 주세요.", "Another app is using the clipboard. Please try again."));
            RefreshStatus();
        }

        /// True if nothing was copied since our write and every file on the clipboard is in our folder.
        bool ClipboardIsOurs
        {
            get
            {
                if (Native.GetClipboardSequenceNumber() != OwnClipboardSequence) return false;
                try
                {
                    if (!Clipboard.ContainsFileDropList()) return false;
                    var files = Clipboard.GetFileDropList();
                    string root = store.Root.TrimEnd('\\') + "\\";
                    return files.Count > 0 && files.Cast<string>().All(f => f.StartsWith(root, StringComparison.OrdinalIgnoreCase));
                }
                catch (ExternalException) { return false; }
            }
        }

        /// Called when the batch becomes empty. Never touches clipboard content written by another app.
        void ClearClipboardIfOurs()
        {
            if (ClipboardIsOurs)
            {
                try { Clipboard.Clear(); } catch (ExternalException) { }
            }
            OwnClipboardSequence = -1;
            CopiedCount = 0;
        }

        // MARK: Actions

        /// When the new-batch delay passes, end the batch so the icon shows no count. The clipboard is left
        /// alone, so the previous batch can still be pasted until something else is copied.
        void ScheduleExpiry()
        {
            expiryTimer.Stop();
            DateTime? last = store.LastCaptureAt;
            if (NewBatchDelay <= 0 || store.Count == 0 || !last.HasValue) return;
            double ms = (last.Value.AddSeconds(NewBatchDelay) - DateTime.UtcNow).TotalMilliseconds;
            if (ms <= 0) { ExpireBatch(); return; }
            expiryTimer.Interval = (int)Math.Min(int.MaxValue, Math.Ceiling(ms) + 50);
            expiryTimer.Start();
        }

        void ExpireBatch()
        {
            if (store.Count == 0) return;
            Log.Write("batch ended: " + NewBatchDelay + "s since last capture (" + store.Count + " image(s) stay on the clipboard)");
            store.StartNew();
            RefreshStatus();
        }

        /// Ctrl+V (or Shift+Insert) somewhere while the clipboard holds this batch: it has been pasted, so the
        /// next capture starts a new batch. The clipboard is left alone, so the same batch pastes again until
        /// something else is copied. Only the sequence number is checked: opening the clipboard here could make
        /// the paste in the other app fail.
        void OnPaste()
        {
            if (store.Count == 0 || isCapturing) return;
            bool ours = Native.GetClipboardSequenceNumber() == OwnClipboardSequence
                        && store.LastCopiedBatchID == store.BatchID && CopiedCount == store.Count;
            if (!ours) return;
            Log.Write("pasted: new batch (" + store.Count + " image(s) stay on the clipboard)");
            expiryTimer.Stop();
            store.StartNew();
            RefreshStatus();
        }

        public void NewBatch()
        {
            expiryTimer.Stop();
            store.StartNew();
            ClearClipboardIfOurs();
            RefreshStatus();
        }

        void DeleteLast()
        {
            if (store.Count == 0) return;
            bool wasOurs = ClipboardIsOurs;
            ClearThumbnails();                   // the next capture reuses this file name
            store.RemoveLast();
            if (store.Count == 0) ClearClipboardIfOurs();
            else if (AutoCopy || wasOurs) CopyBatch();   // do not leave the deleted file on the clipboard
            ScheduleExpiry();
            RefreshStatus();
        }

        public void SetNewBatchDelay(int seconds)
        {
            NewBatchDelay = seconds;
            ScheduleExpiry();
            if (onboardingForm != null && !onboardingForm.IsDisposed) onboardingForm.RefreshContent();
        }

        void TogglePathText()
        {
            PathText = !PathText;
            if (ClipboardIsOurs && store.Count > 0) CopyBatch();
        }

        void ToggleAutoCopy()
        {
            AutoCopy = !AutoCopy;
            if (AutoCopy && store.Count > 0) CopyBatch();
        }

        public void ToggleLoginItem()
        {
            LoginItem.Set(!LoginItem.IsEnabled);
            if (onboardingForm != null && !onboardingForm.IsDisposed) onboardingForm.RefreshContent();
        }

        // MARK: Feedback (GitHub)

        /// Opens a GitHub issue form with the version fields pre-filled (field ids match .github/ISSUE_TEMPLATE).
        static void OpenIssue(string template)
        {
            OpenUrl(Config.RepoUrl + "/issues/new?template=" + template
                    + "&version=" + Uri.EscapeDataString(Config.AppVersion + " (Windows)")
                    + "&macos=" + Uri.EscapeDataString(Config.WindowsVersion));
        }

        void OpenFolder()
        {
            string dir = store.BatchID != null ? store.BatchDir(store.BatchID) : store.Root;
            Directory.CreateDirectory(dir);
            OpenUrl(dir);
        }

        static void OpenUrl(string target)
        {
            try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); }
            catch (Exception e) { Log.Write("could not open " + target + ": " + e.Message); }
        }

        public static void Alert(string title, string text)
        {
            // A tray app has no window of its own; a hidden topmost owner keeps the message in front.
            using (var owner = new Form { TopMost = true, ShowInTaskbar = false, StartPosition = FormStartPosition.Manual,
                                          Location = new Point(-32000, -32000), Size = new Size(1, 1), FormBorderStyle = FormBorderStyle.None })
            {
                owner.Show();
                owner.Activate();
                MessageBox.Show(owner, text, title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }
    }
}
