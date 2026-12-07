using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace CaptureBatch
{
    /// Draws the notification-area icon: a camera when the batch is empty, otherwise the batch count.
    /// (On the Mac the count is text next to the icon; Windows tray icons cannot show text.)
    static class TrayIconRenderer
    {
        static readonly Color Badge = Color.FromArgb(0, 120, 215);   // Windows accent blue

        /// Light taskbar (Windows 11 default light theme) needs a dark glyph; the default dark taskbar a white one.
        static bool LightTaskbar
        {
            get
            {
                try
                {
                    using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                    {
                        object v = k == null ? null : k.GetValue("SystemUsesLightTheme");
                        return v is int && (int)v != 0;
                    }
                }
                catch { return false; }
            }
        }

        public static Icon Render(int count, bool capturing)
        {
            int s = Math.Max(16, SystemInformation.SmallIconSize.Width);
            using (var bmp = new Bitmap(s, s, System.Drawing.Imaging.PixelFormat.Format32bppArgb))
            {
                using (var g = Graphics.FromImage(bmp))
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                    Color fg = LightTaskbar ? Color.FromArgb(32, 32, 32) : Color.White;
                    float f = s / 16f;
                    if (count > 0)
                        DrawCount(g, count, s);   // at 16 px a number alone reads far better than camera + badge
                    else
                        DrawCamera(g, new RectangleF(0.5f * f, 2 * f, 15 * f, 12 * f), fg, capturing);
                }
                IntPtr h = bmp.GetHicon();
                // Icon.FromHandle does not own the handle: copy it, then free the original.
                using (Icon tmp = Icon.FromHandle(h))
                {
                    Icon copy = (Icon)tmp.Clone();
                    Native.DestroyIcon(h);
                    return copy;
                }
            }
        }

        static void DrawCamera(Graphics g, RectangleF r, Color color, bool filled)
        {
            float w = r.Width, h = r.Height;
            float bodyTop = r.Top + h * 0.22f;
            var body = new RectangleF(r.Left, bodyTop, w, r.Bottom - bodyTop);
            float stroke = Math.Max(1.2f, w / 11f);
            using (var path = RoundedRect(body, w * 0.14f))
            using (var pen = new Pen(color, stroke))
            using (var brush = new SolidBrush(color))
            {
                // Viewfinder bump on top.
                var bump = new RectangleF(r.Left + w * 0.3f, r.Top, w * 0.4f, h * 0.3f);
                g.FillRectangle(brush, bump);
                if (filled)
                {
                    g.FillPath(brush, path);
                }
                else
                {
                    g.DrawPath(pen, path);
                    float d = Math.Min(w, body.Height) * 0.5f;
                    g.DrawEllipse(pen, r.Left + (w - d) / 2, body.Top + (body.Height - d) / 2, d, d);
                }
            }
        }

        /// The batch count in white on an accent-blue rounded square filling the icon.
        static void DrawCount(Graphics g, int count, int s)
        {
            string text = count > 99 ? "99+" : count.ToString();
            var box = new RectangleF(0.5f, 0.5f, s - 1, s - 1);
            using (var brush = new SolidBrush(Badge))
            using (var path = RoundedRect(box, s * 0.2f))
                g.FillPath(brush, path);
            float size = s * (text.Length > 2 ? 0.42f : text.Length > 1 ? 0.62f : 0.78f);
            using (var font = new Font("Segoe UI", size, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                var textRect = new RectangleF(-2, s / 32f, s + 4, s);
                g.DrawString(text, font, Brushes.White, textRect, sf);
            }
        }

        static GraphicsPath RoundedRect(RectangleF r, float radius)
        {
            float d = Math.Min(radius * 2, Math.Min(r.Width, r.Height));
            var p = new GraphicsPath();
            p.AddArc(r.Left, r.Top, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Top, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.Left, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }
}
