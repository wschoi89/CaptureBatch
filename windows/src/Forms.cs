using System;
using System.Drawing;
using System.Reflection;
using System.Windows.Forms;

namespace CaptureBatch
{
    static class UI
    {
        public static Font BaseFont { get { return SystemFonts.MessageBoxFont; } }

        public static Label Label(string text, float size = 0, FontStyle style = FontStyle.Regular, int maxWidth = 0)
        {
            var l = new Label { AutoSize = true, Text = text, Margin = new Padding(0, 2, 0, 2) };
            if (size > 0 || style != FontStyle.Regular) l.Font = new Font(BaseFont.FontFamily, size > 0 ? size : BaseFont.Size, style);
            if (maxWidth > 0) l.MaximumSize = new Size(maxWidth, 0);
            return l;
        }

        public static FlowLayoutPanel Column()
        {
            return new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true,
                                         AutoSizeMode = AutoSizeMode.GrowAndShrink, Margin = Padding.Empty };
        }

        public static FlowLayoutPanel Row()
        {
            return new FlowLayoutPanel { FlowDirection = FlowDirection.LeftToRight, WrapContents = false, AutoSize = true,
                                         AutoSizeMode = AutoSizeMode.GrowAndShrink, Margin = Padding.Empty };
        }

        public static Button Button(string text, Action click)
        {
            var b = new Button { Text = text, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(8, 1, 8, 1) };
            b.Click += (s, e) => click();
            return b;
        }

        /// The 512 px app icon embedded in the exe (for the guide header).
        public static Image AppImage()
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("AppIcon.png"))
                return s == null ? null : Image.FromStream(s);
        }

        public static Icon AppIcon()
        {
            try { return Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { return null; }
        }
    }

    /// First-run guide, also reachable from "How to Use…": shortcut, paste, where the icon is, open at login.
    /// A tray app has no window, so this is what users see when they open the app.
    sealed class OnboardingForm : Form
    {
        readonly App app;
        readonly Label captureStep, pasteStep;
        readonly CheckBox loginCheckbox;
        const int TextWidth = 420;

        public OnboardingForm(App app)
        {
            this.app = app;
            Text = "CaptureBatch";
            Font = UI.BaseFont;
            AutoScaleMode = AutoScaleMode.Dpi;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Padding = new Padding(22, 20, 22, 16);
            Icon = UI.AppIcon();

            var stack = UI.Column();

            // Header: icon, name, tagline.
            var header = UI.Row();
            var image = UI.AppImage();
            if (image != null)
            {
                header.Controls.Add(new PictureBox { Image = image, SizeMode = PictureBoxSizeMode.Zoom, Size = new Size(64, 64),
                                                     Margin = new Padding(0, 0, 14, 0) });
            }
            var titles = UI.Column();
            titles.Controls.Add(UI.Label("CaptureBatch", 16, FontStyle.Bold));
            var tagline = UI.Label(Text_("스크린샷을 여러 장 찍고, AI 입력창에 Ctrl+V 한 번으로 모두 첨부하세요.",
                                         "Take several screenshots, then attach them all to your AI chat with a single Ctrl+V."), maxWidth: TextWidth - 80);
            tagline.ForeColor = SystemColors.GrayText;
            titles.Controls.Add(tagline);
            header.Controls.Add(titles);
            header.Margin = new Padding(0, 0, 0, 14);
            stack.Controls.Add(header);

            // Step 1: capture
            captureStep = UI.Label("", maxWidth: TextWidth);
            var change = UI.Button(Text_("단축키 바꾸기…", "Change Shortcut…"), app.OpenShortcutSettings);
            stack.Controls.Add(Step("1", Text_("원하는 만큼 캡처", "Capture as many as you like"), captureStep, change));

            // Step 2: paste
            pasteStep = UI.Label("", maxWidth: TextWidth);
            stack.Controls.Add(Step("2", Text_("한 번에 붙여넣기", "Paste them all at once"), pasteStep));

            var trayNote = UI.Label(Text_(
                "작업 표시줄 오른쪽 아래 알림 영역의 CaptureBatch 아이콘에 현재 장수가 표시됩니다(비어 있으면 카메라 모양). 아이콘이 안 보이면 ^ 를 눌러 숨겨진 아이콘을 열고, 아이콘을 작업 표시줄로 끌어다 놓으세요.",
                "The CaptureBatch icon in the notification area (bottom right of the taskbar) shows how many images are in the batch (a camera when it is empty). Can't see it? Click ^ to show hidden icons and drag the icon onto the taskbar."),
                maxWidth: TextWidth + 30);
            trayNote.ForeColor = SystemColors.GrayText;
            trayNote.Margin = new Padding(0, 4, 0, 14);
            stack.Controls.Add(trayNote);

            // Footer: open at login, Get Started.
            var footer = new TableLayoutPanel { ColumnCount = 2, RowCount = 1, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
                                                Width = TextWidth + 30, Margin = Padding.Empty };
            footer.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            footer.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            loginCheckbox = new CheckBox { Text = Text_("Windows 시작 시 자동 실행", "Open at login"), AutoSize = true, Anchor = AnchorStyles.Left };
            loginCheckbox.Click += (s, e) => { app.ToggleLoginItem(); RefreshContent(); };
            var done = UI.Button(Text_("시작하기", "Get Started"), () =>
            {
                Settings.SetBool(Settings.DidShowOnboarding, true);
                Close();
            });
            done.Anchor = AnchorStyles.Right;
            footer.Controls.Add(loginCheckbox, 0, 0);
            footer.Controls.Add(done, 1, 0);
            stack.Controls.Add(footer);
            AcceptButton = done;

            Controls.Add(stack);
            // Closing with ✕ counts as seen too.
            FormClosed += (s, e) => Settings.SetBool(Settings.DidShowOnboarding, true);
        }

        static string Text_(string ko, string en) { return CaptureBatch.Text.L(ko, en); }

        static Control Step(string number, string title, params Control[] body)
        {
            var row = UI.Row();
            row.Margin = new Padding(0, 0, 0, 12);
            var badge = UI.Label(number, 12, FontStyle.Bold);
            badge.ForeColor = Color.FromArgb(0, 120, 215);
            badge.MinimumSize = new Size(26, 0);
            row.Controls.Add(badge);
            var column = UI.Column();
            column.Controls.Add(UI.Label(title, 10.5f, FontStyle.Bold));
            foreach (Control c in body)
            {
                c.Margin = new Padding(0, 3, 0, 3);
                column.Controls.Add(c);
            }
            row.Controls.Add(column);
            return row;
        }

        public void RefreshContent()
        {
            string capture = Text_(
                app.CaptureHotKey.Display + " 키를 누르고 영역을 드래그하세요. Space를 누르면 창을 골라 찍고, Esc를 누르면 취소합니다.",
                "Press " + app.CaptureHotKey.Display + " and drag over an area. Press Space to pick a window, Esc to cancel.");
            if (app.HotKeyFailed(1))
            {
                capture += "\n" + Text_("⚠ 이 단축키를 다른 앱이 쓰고 있습니다. 다른 조합으로 바꾸세요.",
                                        "⚠ Another app already uses this shortcut. Please pick a different one.");
            }
            captureStep.Text = capture;

            string paste = Text_("ChatGPT · Claude · Claude Code 입력창에서 Ctrl+V를 한 번 누르면 모든 캡처가 각각 첨부됩니다. 붙여넣으면 숫자가 사라지고 다음 캡처부터 새 묶음이 시작됩니다(방금 묶음은 다른 걸 복사하기 전까지 다시 붙여넣을 수 있음).",
                                 "In ChatGPT, Claude or Claude Code, press Ctrl+V once: every capture is attached as its own image. Once you paste, the count resets and the next capture starts a new batch (the pasted batch still pastes again until you copy something else).");
            string newBatch = app.NewBatchHotKey.Display;
            if (app.NewBatchDelay > 0)
            {
                string d = CaptureBatch.Text.Duration(app.NewBatchDelay);
                paste += " " + Text_("붙여넣지 않아도 마지막 캡처하고 " + d + " 뒤에는 새 묶음이 시작됩니다.",
                                     "Without a paste, a new batch starts " + d + " after your last capture.");
            }
            paste += " " + Text_("바로 새로 시작하려면 " + newBatch + " 키를 누르세요.", "Press " + newBatch + " to start over right away.");
            pasteStep.Text = paste;
            loginCheckbox.Checked = LoginItem.IsEnabled;
        }
    }

    /// Click to record; the next key combination becomes the shortcut. Esc cancels.
    sealed class ShortcutRecorder : Button
    {
        public Action OnStart = delegate { };
        public Action<HotKeySpec> OnFinish = delegate { };
        public bool Recording { get; private set; }

        public void Start()
        {
            Recording = true;
            Text = CaptureBatch.Text.L("키 조합을 누르세요… (Esc 취소)", "Press a key combination… (Esc to cancel)");
            Focus();
            OnStart();
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (!Recording) return base.ProcessCmdKey(ref msg, keyData);
            Keys key = keyData & Keys.KeyCode;
            if (key == Keys.Escape) { Finish(null); return true; }
            // Wait for a real key; modifiers alone are not a shortcut.
            if (key == Keys.ShiftKey || key == Keys.ControlKey || key == Keys.Menu || key == Keys.LWin || key == Keys.RWin) return true;
            int mods = 0;
            if ((keyData & Keys.Control) != 0) mods |= Native.MOD_CONTROL;
            if ((keyData & Keys.Alt) != 0) mods |= Native.MOD_ALT;
            if ((keyData & Keys.Shift) != 0) mods |= Native.MOD_SHIFT;
            if (Native.GetKeyState(0x5B) < 0 || Native.GetKeyState(0x5C) < 0) mods |= Native.MOD_WIN;
            var spec = new HotKeySpec(key, mods);
            if (!spec.HasRequiredModifier)
            {
                System.Media.SystemSounds.Beep.Play();
                Text = CaptureBatch.Text.L("Ctrl · Alt · Win 중 하나 이상과 함께 누르세요", "Include at least one of Ctrl, Alt or Win");
                return true;
            }
            Finish(spec);
            return true;
        }

        protected override void OnLostFocus(EventArgs e)
        {
            base.OnLostFocus(e);
            if (Recording) Finish(null);
        }

        void Finish(HotKeySpec spec)
        {
            if (!Recording) return;
            Recording = false;
            OnFinish(spec);
        }
    }

    sealed class ShortcutForm : Form
    {
        readonly App app;
        readonly ShortcutRecorder captureButton = new ShortcutRecorder();
        readonly ShortcutRecorder newBatchButton = new ShortcutRecorder();
        readonly Label note;

        public ShortcutForm(App app)
        {
            this.app = app;
            Text = CaptureBatch.Text.L("CaptureBatch 단축키", "CaptureBatch Shortcuts");
            Font = UI.BaseFont;
            AutoScaleMode = AutoScaleMode.Dpi;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Padding = new Padding(20);
            Icon = UI.AppIcon();

            var grid = new TableLayoutPanel { ColumnCount = 2, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Margin = new Padding(0, 0, 0, 10) };
            int id = 1;
            foreach (var pair in new[] { Tuple.Create(captureButton, CaptureBatch.Text.L("캡처", "Capture")),
                                         Tuple.Create(newBatchButton, CaptureBatch.Text.L("새 묶음", "New batch")) })
            {
                ShortcutRecorder b = pair.Item1;
                int which = id++;
                b.MinimumSize = new Size(280, 30);
                b.AutoSize = true;
                b.Click += (s, e) => { if (!b.Recording) b.Start(); };
                // While recording, unregister global shortcuts so they do not swallow the keys.
                b.OnStart = app.SuspendHotKeys;
                b.OnFinish = spec => Finished(which, spec);
                var label = UI.Label(pair.Item2);
                label.Anchor = AnchorStyles.Right;
                label.Margin = new Padding(0, 0, 10, 0);
                grid.Controls.Add(label);
                grid.Controls.Add(b);
            }
            note = UI.Label("", maxWidth: 400);
            note.ForeColor = SystemColors.GrayText;
            note.Margin = new Padding(0, 0, 0, 12);
            var reset = UI.Button(CaptureBatch.Text.L("기본값으로", "Restore Defaults") + " (" + Config.DefaultCaptureHotKey.Display + " · " + Config.DefaultNewBatchHotKey.Display + ")",
                                  ResetDefaults);
            var stack = UI.Column();
            stack.Controls.Add(grid);
            stack.Controls.Add(note);
            stack.Controls.Add(reset);
            Controls.Add(stack);
        }

        public void RefreshContent()
        {
            captureButton.Text = app.CaptureHotKey.Display;
            newBatchButton.Text = app.NewBatchHotKey.Display;
            string text = CaptureBatch.Text.L("버튼을 누른 뒤 원하는 키 조합을 누르세요. Ctrl · Alt · Win 중 하나 이상이 필요합니다.",
                                              "Click a button, then press the combination you want. It must include Ctrl, Alt or Win.");
            if (app.HotKeyFailed(1) || app.HotKeyFailed(2))
            {
                text += "\n" + CaptureBatch.Text.L("⚠ 다른 앱이나 Windows가 이미 쓰는 조합입니다. 다른 조합을 고르세요.",
                                                   "⚠ Another app or Windows already uses this combination. Please pick a different one.");
            }
            if (app.CaptureHotKey.ConflictsWithSystemScreenshot || app.NewBatchHotKey.ConflictsWithSystemScreenshot)
            {
                text += "\n" + CaptureBatch.Text.L("⚠ Win+Shift+S는 Windows 캡처 도구 단축키입니다.", "⚠ Win+Shift+S is the Windows Snipping Tool shortcut.");
            }
            note.Text = text;
        }

        void Finished(int id, HotKeySpec spec)
        {
            if (spec != null)
            {
                HotKeySpec other = id == 1 ? app.NewBatchHotKey : app.CaptureHotKey;
                if (spec.Equals(other)) System.Media.SystemSounds.Beep.Play();
                else if (id == 1) app.CaptureHotKey = spec;
                else app.NewBatchHotKey = spec;
            }
            app.RegisterHotKeys();
            RefreshContent();
        }

        void ResetDefaults()
        {
            app.CaptureHotKey = Config.DefaultCaptureHotKey;
            app.NewBatchHotKey = Config.DefaultNewBatchHotKey;
            app.RegisterHotKeys();
            RefreshContent();
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            // Closing mid-recording must not leave the global shortcuts unregistered.
            if (captureButton.Recording || newBatchButton.Recording) app.RegisterHotKeys();
            base.OnFormClosing(e);
        }
    }
}
