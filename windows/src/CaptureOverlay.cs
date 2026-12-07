using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Windows.Forms;

namespace CaptureBatch
{
    /// Interactive area capture, the counterpart of `screencapture -i` on the Mac.
    /// The screen is frozen first, then one borderless window covers every display:
    /// drag to select an area, Space to switch to picking a window, Esc or right-click to cancel.
    /// Coordinates are physical pixels (the app is per-monitor DPI aware), so mixed-DPI setups work.
    sealed class CaptureOverlay : Form
    {
        readonly Bitmap shot;          // the frozen screen, virtual-screen sized
        readonly Bitmap dimmed;        // the same, darkened
        readonly Rectangle virt;       // virtual screen in screen coordinates
        readonly List<Rectangle> windows;   // top-level windows, front to back, in client coordinates
        bool windowMode;
        Point? dragStart;
        Rectangle selection;           // client coordinates
        Rectangle hoverWindow;
        Rectangle result;
        readonly Font labelFont;

        /// Shows the overlay and returns the selected area, or null if cancelled.
        public static Bitmap Run()
        {
            Rectangle virt = SystemInformation.VirtualScreen;
            var windows = VisibleWindows(virt);   // before our window appears
            var shot = new Bitmap(virt.Width, virt.Height, PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(shot))
                g.CopyFromScreen(virt.Left, virt.Top, 0, 0, virt.Size, CopyPixelOperation.SourceCopy);

            using (var overlay = new CaptureOverlay(shot, virt, windows))
            {
                overlay.ShowDialog();
                Rectangle r = overlay.result;
                if (r.Width < 1 || r.Height < 1) { shot.Dispose(); return null; }
                Bitmap crop = shot.Clone(r, PixelFormat.Format32bppArgb);
                shot.Dispose();
                return crop;
            }
        }

        CaptureOverlay(Bitmap shot, Rectangle virt, List<Rectangle> windows)
        {
            this.shot = shot;
            this.virt = virt;
            this.windows = windows;
            dimmed = new Bitmap(shot.Width, shot.Height, PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(dimmed))
            using (var shade = new SolidBrush(Color.FromArgb(110, 0, 0, 0)))
            {
                g.DrawImageUnscaled(shot, 0, 0);
                g.FillRectangle(shade, 0, 0, shot.Width, shot.Height);
            }
            labelFont = new Font("Segoe UI", 9f, FontStyle.Regular);

            Text = "CaptureBatch";
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            ShowInTaskbar = false;
            TopMost = true;
            KeyPreview = true;
            Cursor = Cursors.Cross;
            DoubleBuffered = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
            AutoScaleMode = AutoScaleMode.None;
            Bounds = virt;
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            Bounds = virt;     // again, in case Windows adjusted it while showing
            Activate();
            Focus();
        }

        // Windows does not always give the overlay keyboard focus (or another window takes it back), so it must
        // not depend on focus: losing it does not cancel, and while the overlay is open Esc and Space are global
        // hotkeys that reach it whatever window has focus.
        const int EscHotKey = 0xCB01, SpaceHotKey = 0xCB02;

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Native.RegisterHotKey(Handle, EscHotKey, Native.MOD_NOREPEAT, (int)Keys.Escape);
            Native.RegisterHotKey(Handle, SpaceHotKey, Native.MOD_NOREPEAT, (int)Keys.Space);
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            Native.UnregisterHotKey(Handle, EscHotKey);
            Native.UnregisterHotKey(Handle, SpaceHotKey);
            base.OnFormClosed(e);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_HOTKEY)
            {
                int id = m.WParam.ToInt32();
                if (id == EscHotKey) { Cancel(); return; }
                if (id == SpaceHotKey) { ToggleWindowMode(); return; }
            }
            base.WndProc(ref m);
        }

        void ToggleWindowMode()
        {
            if (dragStart != null) return;
            windowMode = !windowMode;
            Cursor = windowMode ? Cursors.Hand : Cursors.Cross;
            selection = Rectangle.Empty;
            UpdateHover(PointToClient(Cursor.Position));
            Invalidate();
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Escape) { Cancel(); return; }
            if (e.KeyCode == Keys.Space) ToggleWindowMode();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Right) { Cancel(); return; }
            if (e.Button != MouseButtons.Left) return;
            if (windowMode)
            {
                if (!hoverWindow.IsEmpty) Finish(hoverWindow);
                return;
            }
            dragStart = e.Location;
            SetSelection(new Rectangle(e.Location, Size.Empty));
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (windowMode) { UpdateHover(e.Location); return; }
            if (dragStart == null) return;
            Point a = dragStart.Value, b = e.Location;
            // Include the pixel under the cursor, like screencapture.
            SetSelection(Rectangle.FromLTRB(Math.Min(a.X, b.X), Math.Min(a.Y, b.Y), Math.Max(a.X, b.X) + 1, Math.Max(a.Y, b.Y) + 1));
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left || dragStart == null) return;
            dragStart = null;
            // A click without a drag selects nothing; keep the overlay open (Esc cancels).
            if (selection.Width < 4 || selection.Height < 4) { SetSelection(Rectangle.Empty); return; }
            Finish(selection);
        }

        void Finish(Rectangle clientRect)
        {
            result = Rectangle.Intersect(clientRect, new Rectangle(Point.Empty, shot.Size));
            DialogResult = DialogResult.OK;
            Close();
        }

        void Cancel()
        {
            result = Rectangle.Empty;
            DialogResult = DialogResult.Cancel;
            Close();
        }

        void SetSelection(Rectangle r)
        {
            Rectangle old = selection;
            selection = r;
            // The hint shows only while nothing is selected: repaint everything when that changes.
            if (old.Width <= 1 || old.Height <= 1 || r.Width <= 1 || r.Height <= 1) { Invalidate(); return; }
            InvalidateArea(old);
            InvalidateArea(r);
        }

        void UpdateHover(Point p)
        {
            Rectangle hit = Rectangle.Empty;
            foreach (Rectangle w in windows)
            {
                if (w.Contains(p)) { hit = w; break; }
            }
            if (hit == hoverWindow) return;
            Rectangle old = hoverWindow;
            hoverWindow = hit;
            InvalidateArea(old);
            InvalidateArea(hit);
        }

        /// The rectangle plus its border and the size label below or above it.
        void InvalidateArea(Rectangle r)
        {
            if (r.Width <= 0 || r.Height <= 0) return;
            Rectangle grown = r;
            grown.Inflate(4, 4);
            Invalidate(grown);
            Invalidate(LabelBounds(r, true));
            Invalidate(LabelBounds(r, false));
        }

        Rectangle LabelBounds(Rectangle r, bool below)
        {
            Size size = TextRenderer.MeasureText(SizeLabel(r), labelFont);
            int w = size.Width + 10, h = size.Height + 4;
            int y = below ? r.Bottom + 6 : r.Top - h - 6;
            return new Rectangle(r.Left, y, w, h);
        }

        static string SizeLabel(Rectangle r) { return r.Width + " × " + r.Height; }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.CompositingMode = CompositingMode.SourceCopy;
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.DrawImage(dimmed, e.ClipRectangle, e.ClipRectangle, GraphicsUnit.Pixel);

            Rectangle r = windowMode ? hoverWindow : selection;
            if (r.Width > 0 && r.Height > 0)
            {
                Rectangle bright = Rectangle.Intersect(r, e.ClipRectangle);
                if (!bright.IsEmpty) g.DrawImage(shot, bright, bright, GraphicsUnit.Pixel);
                g.CompositingMode = CompositingMode.SourceOver;
                using (var pen = new Pen(Color.White, 1))
                    g.DrawRectangle(pen, r.X - 1, r.Y - 1, r.Width + 1, r.Height + 1);
                if (windowMode)
                {
                    using (var pen = new Pen(Color.FromArgb(0, 120, 215), 3))
                        g.DrawRectangle(pen, r.X + 1, r.Y + 1, r.Width - 3, r.Height - 3);
                }
                DrawSizeLabel(g, r);
            }
            else if (!windowMode)
            {
                g.CompositingMode = CompositingMode.SourceOver;
                DrawHint(g);
            }
        }

        void DrawSizeLabel(Graphics g, Rectangle r)
        {
            Rectangle label = LabelBounds(r, true);
            if (label.Bottom > ClientSize.Height) label = LabelBounds(r, false);
            if (label.Top < 0) label.Y = r.Top + 6;
            using (var bg = new SolidBrush(Color.FromArgb(200, 0, 0, 0)))
                g.FillRectangle(bg, label);
            TextRenderer.DrawText(g, SizeLabel(r), labelFont, label, Color.White,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }

        /// A short hint at the top of the display under the cursor until the first drag.
        void DrawHint(Graphics g)
        {
            string hint = CaptureBatch.Text.L("드래그해서 영역 선택 · Space: 창 선택 · Esc: 취소",
                                              "Drag to select an area · Space: pick a window · Esc: cancel");
            Screen screen = Screen.FromPoint(Cursor.Position);
            Rectangle s = screen.Bounds;
            s.Offset(-virt.Left, -virt.Top);
            Size size = TextRenderer.MeasureText(hint, labelFont);
            var box = new Rectangle(s.Left + (s.Width - size.Width - 24) / 2, s.Top + 24, size.Width + 24, size.Height + 12);
            using (var bg = new SolidBrush(Color.FromArgb(200, 0, 0, 0)))
                g.FillRectangle(bg, box);
            TextRenderer.DrawText(g, hint, labelFont, box, Color.White, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }

        /// Visible top-level windows, front to back, clipped to the virtual screen, in overlay coordinates.
        static List<Rectangle> VisibleWindows(Rectangle virt)
        {
            var list = new List<Rectangle>();
            Native.EnumWindows((hWnd, _) =>
            {
                if (!Native.IsWindowVisible(hWnd) || Native.IsIconic(hWnd) || Native.IsCloaked(hWnd)) return true;
                int ex = Native.GetWindowLong(hWnd, Native.GWL_EXSTYLE);
                string cls = Native.ClassName(hWnd);
                bool shell = cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd";
                if (!shell && ((ex & Native.WS_EX_TOOLWINDOW) != 0 || (ex & Native.WS_EX_NOACTIVATE) != 0)) return true;
                Rectangle r = Rectangle.Intersect(Native.WindowBounds(hWnd), virt);
                if (r.Width < 8 || r.Height < 8) return true;
                r.Offset(-virt.Left, -virt.Top);
                list.Add(r);
                return true;
            }, IntPtr.Zero);
            return list;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                dimmed.Dispose();
                labelFont.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
