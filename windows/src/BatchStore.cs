using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

namespace CaptureBatch
{
    /// Captured images on disk: %LOCALAPPDATA%\CaptureBatch\batches\<batchID>\001.png, 002.png, …
    sealed class BatchStore
    {
        public readonly string Root = Path.Combine(Config.DataDir, "batches");
        public string BatchID { get; private set; }
        readonly List<string> images = new List<string>();
        public IList<string> Images { get { return images.AsReadOnly(); } }
        public int Count { get { return images.Count; } }

        public DateTime? LastCaptureAt
        {
            get { return Settings.GetTime(Settings.LastCaptureAt); }
            set { Settings.SetTime(Settings.LastCaptureAt, value); }
        }
        public string LastCopiedBatchID
        {
            get { return Settings.GetString(Settings.LastCopiedBatchID); }
            set { Settings.SetString(Settings.LastCopiedBatchID, value); }
        }

        public string BatchDir(string id) { return Path.Combine(Root, id); }

        static readonly Regex ImageName = new Regex(@"^\d{3}\.png$");

        /// Continue the current batch after a relaunch.
        public void Restore()
        {
            Directory.CreateDirectory(Root);
            string id = Settings.GetString(Settings.CurrentBatchID);
            if (id == null) return;
            string dir = BatchDir(id);
            var pngs = Directory.Exists(dir)
                ? Directory.GetFiles(dir).Where(p => ImageName.IsMatch(Path.GetFileName(p))).OrderBy(p => p, StringComparer.OrdinalIgnoreCase).ToList()
                : new List<string>();
            if (pngs.Count == 0)
            {
                SetBatchID(null);
            }
            else
            {
                BatchID = id;
                images.AddRange(pngs);
            }
        }

        /// Delete batch folders older than Config.KeepBatchesFor and leftover temp captures.
        public void Cleanup()
        {
            var keep = new HashSet<string>(new[] { BatchID, LastCopiedBatchID }.Where(s => s != null), StringComparer.OrdinalIgnoreCase);
            DateTime cutoff = DateTime.Now - Config.KeepBatchesFor;
            try
            {
                foreach (string f in Directory.GetFiles(Root, "capture-tmp-*"))
                    TryDelete(f);
                foreach (string d in Directory.GetDirectories(Root))
                {
                    if (keep.Contains(Path.GetFileName(d))) continue;
                    if (Directory.GetLastWriteTime(d) < cutoff)
                    {
                        try { Directory.Delete(d, true); } catch { }
                    }
                }
            }
            catch (Exception e) { Log.Write("cleanup failed: " + e.Message); }
        }

        /// Save a capture into the current batch as the next number, creating the batch if needed.
        public void Add(Bitmap image)
        {
            Directory.CreateDirectory(Root);
            string tmp = Path.Combine(Root, "capture-tmp-" + Guid.NewGuid().ToString("N") + ".png");
            image.Save(tmp, ImageFormat.Png);

            if (BatchID == null) SetBatchID(NewBatchID());
            string dir = BatchDir(BatchID);
            Directory.CreateDirectory(dir);
            string dest = Path.Combine(dir, FileName(images.Count + 1));
            if (File.Exists(dest)) File.Delete(dest);
            File.Move(tmp, dest);
            images.Add(dest);
            LastCaptureAt = DateTime.UtcNow;
        }

        public void RemoveLast()
        {
            if (images.Count == 0) return;
            TryDelete(images[images.Count - 1]);
            images.RemoveAt(images.Count - 1);
        }

        /// Remove one image and renumber the rest so names stay 001…N (Add relies on that).
        public void Remove(int index)
        {
            if (index < 0 || index >= images.Count) return;
            TryDelete(images[index]);
            images.RemoveAt(index);
            for (int i = index; i < images.Count; i++)
            {
                string dest = Path.Combine(Path.GetDirectoryName(images[i]), FileName(i + 1));
                try { File.Move(images[i], dest); images[i] = dest; } catch { }
            }
        }

        /// Start a new batch. Old files stay (they may still be on the clipboard); Cleanup removes them later.
        public void StartNew()
        {
            SetBatchID(null);
            images.Clear();
            LastCaptureAt = null;
        }

        void SetBatchID(string id)
        {
            BatchID = id;
            Settings.SetString(Settings.CurrentBatchID, id);
        }

        static string FileName(int n) { return n.ToString("000", CultureInfo.InvariantCulture) + ".png"; }

        static string NewBatchID() { return DateTime.Now.ToString("yyyyMMdd-HHmmss-fff", CultureInfo.InvariantCulture); }

        static void TryDelete(string path)
        {
            try { File.Delete(path); } catch { }
        }
    }
}
