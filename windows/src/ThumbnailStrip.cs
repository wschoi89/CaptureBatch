using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace CaptureBatch
{
    /// A single row of thumbnails shown inside the tray menu. Click a thumbnail to open it,
    /// click its ✕ to delete it. Scrolls horizontally (mouse wheel or scroll bar) past MaxVisible images.
    sealed class ThumbnailStrip : Control
    {
        public const int MaxVisible = 4;
        public Action<int> OnOpen = delegate { };
        public Action<int> OnDelete = delegate { };

        readonly float scale;
        readonly int cellW, cellH, gap, close, pad;
        readonly HScrollBar scroll = new HScrollBar();
        readonly ToolTip tip = new ToolTip();
        List<Image> images = new List<Image>();
        int offset;
        int hoverIndex = -1;
        bool hoverClose;

        public ThumbnailStrip(float scale)
        {
            this.scale = scale;
            cellW = S(96); cellH = S(60); gap = S(8); close = S(18); pad = S(6);
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = SystemColors.Menu;
            Cursor = Cursors.Hand;
            scroll.Visible = false;
            scroll.SmallChange = cellW + gap;
            scroll.Scroll += (s, e) => { offset = scroll.Value; Invalidate(); };
            Controls.Add(scroll);
        }

        int S(int v) { return (int)Math.Round(v * scale); }

        public static Size ThumbnailPixels(float scale)
        {
            return new Size((int)Math.Round(96 * scale), (int)Math.Round(60 * scale));
        }

        public void SetImages(List<Image> list)
        {
            images = list;
            int total = Math.Max(0, images.Count * (cellW + gap) - gap);
            int visible = Math.Min(total, MaxVisible * (cellW + gap) - gap);
            bool overflow = total > visible;
            int barH = overflow ? SystemInformation.HorizontalScrollBarHeight : 0;
            Size = new Size(visible + pad * 2, cellH + pad * 2 + barH);
            scroll.Visible = overflow;
            if (overflow)
            {
                scroll.SetBounds(pad, pad * 2 + cellH - S(2), visible, barH);
                scroll.Minimum = 0;
                scroll.LargeChange = visible;
                scroll.Maximum = total - 1;
                offset = Math.Min(offset, total - visible);
                scroll.Value = Math.Max(0, offset);
            }
            else
            {
                offset = 0;
            }
            Invalidate();
        }

        Rectangle CellRect(int i) { return new Rectangle(pad + i * (cellW + gap) - offset, pad, cellW, cellH); }
        Rectangle CloseRect(int i)
        {
            Rectangle c = CellRect(i);
            return new Rectangle(c.Right - close - S(3), c.Top + S(3), close, close);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.SetClip(new Rectangle(pad, 0, Width - pad * 2, Height));
            using (var border = new Pen(SystemColors.ControlDark))
            using (var cellBg = new SolidBrush(SystemColors.ControlLight))
            using (var badge = new SolidBrush(Color.FromArgb(140, 0, 0, 0)))
            using (var font = new Font("Segoe UI", 7.5f, FontStyle.Bold, GraphicsUnit.Point))
            {
                for (int i = 0; i < images.Count; i++)
                {
                    Rectangle c = CellRect(i);
                    if (c.Right < 0 || c.Left > Width) continue;
                    g.FillRectangle(cellBg, c);
                    Image img = images[i];
                    if (img != null)
                    {
                        float k = Math.Min((float)c.Width / img.Width, (float)c.Height / img.Height);
                        int w = Math.Max(1, (int)(img.Width * k)), h = Math.Max(1, (int)(img.Height * k));
                        g.DrawImage(img, c.Left + (c.Width - w) / 2, c.Top + (c.Height - h) / 2, w, h);
                    }
                    g.DrawRectangle(i == hoverIndex && !hoverClose ? SystemPens.Highlight : border, c.X, c.Y, c.Width - 1, c.Height - 1);

                    // Number badge, bottom left.
                    string n = (i + 1).ToString();
                    Size ts = TextRenderer.MeasureText(n, font);
                    var nb = new Rectangle(c.Left + S(4), c.Bottom - S(4) - S(14), Math.Max(S(16), ts.Width), S(14));
                    g.FillRectangle(badge, nb);
                    TextRenderer.DrawText(g, n, font, nb, Color.White, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);

                    // ✕, top right.
                    Rectangle x = CloseRect(i);
                    bool hot = i == hoverIndex && hoverClose;
                    using (var xb = new SolidBrush(hot ? Color.FromArgb(220, 196, 43, 28) : Color.FromArgb(170, 0, 0, 0)))
                        g.FillEllipse(xb, x);
                    using (var pen = new Pen(Color.White, Math.Max(1.5f, 1.6f * scale)))
                    {
                        float m = x.Width * 0.32f;
                        g.DrawLine(pen, x.Left + m, x.Top + m, x.Right - m, x.Bottom - m);
                        g.DrawLine(pen, x.Right - m, x.Top + m, x.Left + m, x.Bottom - m);
                    }
                }
            }
        }

        int HitCell(Point p, out bool onClose)
        {
            onClose = false;
            for (int i = 0; i < images.Count; i++)
            {
                if (CloseRect(i).Contains(p)) { onClose = true; return i; }
                if (CellRect(i).Contains(p)) return i;
            }
            return -1;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            bool onClose;
            int i = HitCell(e.Location, out onClose);
            if (i != hoverIndex || onClose != hoverClose)
            {
                hoverIndex = i;
                hoverClose = onClose;
                tip.SetToolTip(this, i < 0 ? null : onClose ? CaptureBatch.Text.L("이 장 삭제", "Delete this image") : CaptureBatch.Text.L("열기", "Open"));
                Invalidate();
            }
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            hoverIndex = -1;
            Invalidate();
        }

        protected override void OnMouseClick(MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            bool onClose;
            int i = HitCell(e.Location, out onClose);
            if (i < 0) return;
            if (onClose) OnDelete(i); else OnOpen(i);
        }

        protected override void OnMouseWheel(MouseEventArgs e)
        {
            if (!scroll.Visible) return;
            int v = Math.Max(0, Math.Min(scroll.Maximum - scroll.LargeChange + 1, scroll.Value - Math.Sign(e.Delta) * scroll.SmallChange));
            scroll.Value = v;
            offset = v;
            Invalidate();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) tip.Dispose();
            base.Dispose(disposing);
        }
    }
}
