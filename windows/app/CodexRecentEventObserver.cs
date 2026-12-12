using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;

namespace AITaskMonitor.CodexObservation
{
    // This is a hint about an observed append, not a lifecycle or liveness result.
    public sealed class RecentEventSnapshot
    {
        public bool HasEvent { get; internal set; }
        public bool BaselineReady { get; internal set; }
        public long CheckCount { get; internal set; }
        public string IdentityToken { get; internal set; }
        public long FileLength { get; internal set; }
        public long LastWriteUtcTicks { get; internal set; }
    }

    // A lifecycle result is useful only together with the exact source
    // identity and file version that were checked by the background reader.
    public sealed class LongLifecycleSnapshot
    {
        public bool Ready { get; internal set; }
        public string IdentityToken { get; internal set; }
        public string Lifecycle { get; internal set; }
        public string TurnId { get; internal set; }
        public long StartedUtcTicks { get; internal set; }
        public long FileLength { get; internal set; }
        public long LastWriteUtcTicks { get; internal set; }
        // SHA-256 of the last (at most) 256 bytes ending at FileLength. The
        // result describes that complete prefix, not necessarily current EOF.
        public string AnchorDigest { get; internal set; }
        // SHA-256 of the last TailLength bytes of this same prefix.
        public int TailLength { get; internal set; }
        public string TailDigest { get; internal set; }
        // Set for an incrementally advanced proof. These values allow the
        // consumer to validate the same byte range before deriving activity.
        public long FromFileLength { get; internal set; }
        public string DeltaDigest { get; internal set; }
        public long BytesScanned { get; internal set; }
        public long CheckCount { get; internal set; }
        internal object Issuer;
        internal string SourceThreadId, SourcePath;
    }

    public sealed class LifecyclePrefixSnapshot
    {
        public bool Ready { get; internal set; }
        public bool Invalid { get; internal set; }
        public string Digest { get; internal set; }
        public long BytesScanned { get; internal set; }
        public long ValidatedLength { get; internal set; }
        public long ValidatedWriteTicks { get; internal set; }
    }

    // All filesystem access and JSON decoding happen on a single worker.
    // The caller remains responsible for validating discovery, handling source
    // uncertainty and deciding which card to show.
    public sealed class CodexRecentEventObserver : IDisposable
    {
        // The rollout reader exposes at most 768 verified paths per snapshot.
        // Keep at least that many baselines so one extra candidate cannot evict
        // every active session on each UI refresh.
        private const int MaximumEntries = 768;
        private const int EntriesPerPass = 64;
        private const int PriorityPerPass = 8;
        private const int PassDelayMilliseconds = 250;
        private const int IdleSeconds = 30;
        private const int MaximumHeader = 65536;
        private const int MaximumLine = 1048576;
        private const int MaximumAppend = 2097152;
        private const int MaximumProofAdvance = 8388608;
        private const int ProofTailBytes = 8388608;
        private const int BytesPerPass = 262144;
        private const int AnchorLength = 256;
        private readonly object gate = new object();
        private readonly object proofIssuer = new object();
        private readonly string root;
        private readonly WaitHandle fixtureGate;
        private readonly CodexLongLifecycleReader longReader;
        private readonly CodexLifecyclePrefixReader prefixReader;
        private readonly Dictionary<string, Entry> entries = new Dictionary<string, Entry>(StringComparer.Ordinal);
        private Task worker;
        private bool disposed;
        private long generation;
        private string lastVisited = "", lastPriority = "";

        private sealed class Entry
        {
            public string Id, Path;
            public long Generation, Requested, Checked, Checks;
            public Cursor Cursor;
        }

        private sealed class Cursor
        {
            public uint Volume, IndexHigh, IndexLow;
            public long Offset, WriteStamp;
            public byte[] Header, Anchor, Partial;
            public bool SkipBaselinePartial, Observed, PendingEvidence;
            public string IdentityToken;
            public long FileLength, LastWriteUtcTicks;

            public Cursor Copy()
            {
                return (Cursor)MemberwiseClone();
            }
        }

        private sealed class Request
        {
            public string Id, Path;
            public long Generation;
            public Cursor Cursor;
        }

        public CodexRecentEventObserver(string sessionsDirectory) : this(sessionsDirectory, null) { }

        // Used by isolated tests to hold the worker without blocking Snapshot.
        public CodexRecentEventObserver(string sessionsDirectory, WaitHandle fixtureGate)
        {
            root = Path.GetFullPath(sessionsDirectory).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            this.fixtureGate = fixtureGate;
            longReader = new CodexLongLifecycleReader(root, fixtureGate);
            prefixReader = new CodexLifecyclePrefixReader(root, fixtureGate);
        }

        public LongLifecycleSnapshot LongLifecycle(string threadId, string path, string identity)
        {
            LongLifecycleSnapshot proof = longReader.Snapshot(threadId, path, identity);
            if (proof.Ready)
            {
                proof.Issuer = proofIssuer;
                proof.SourceThreadId = threadId;
                proof.SourcePath = Path.GetFullPath(path);
            }
            return proof;
        }

        // Advance a proof for a complete prefix without requiring the writer
        // to stop. The returned version is the sampled complete boundary, not
        // a claim that no bytes have arrived after it.
        public LongLifecycleSnapshot AdvanceLongSnapshot(string threadId, string path, string identity,
                                                         LongLifecycleSnapshot proof)
        {
            byte[] range = null, check = null, delta = null;
            try
            {
                lock (gate) { if (disposed) return new LongLifecycleSnapshot(); }
                if (proof == null || !proof.Ready || !Object.ReferenceEquals(proof.Issuer, proofIssuer) ||
                    !ValidId(threadId, 128, false) || !String.Equals(threadId, proof.SourceThreadId, StringComparison.Ordinal) ||
                    String.IsNullOrEmpty(identity) || !String.Equals(identity, proof.IdentityToken, StringComparison.Ordinal) ||
                    !ValidTurn(proof.TurnId) || proof.FileLength <= 0 || proof.LastWriteUtcTicks <= 0 ||
                    proof.TailLength != (int)Math.Min((long)ProofTailBytes, proof.FileLength) || String.IsNullOrEmpty(proof.TailDigest) ||
                    (proof.Lifecycle != "task_started" && proof.Lifecycle != "task_complete" && proof.Lifecycle != "turn_aborted"))
                    return new LongLifecycleSnapshot();
                string normalized = Path.GetFullPath(path);
                if (!normalized.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) ||
                    !normalized.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase) ||
                    !String.Equals(normalized, proof.SourcePath, StringComparison.OrdinalIgnoreCase))
                    return new LongLifecycleSnapshot();

                using (SafeFileHandle handle = OpenRead(normalized))
                using (FileStream file = new FileStream(handle, FileAccess.Read, 4096, false))
                {
                    FileIdentity before = Identify(handle, normalized);
                    long beforeTicks = DateTime.FromFileTimeUtc(before.WriteStamp).Ticks;
                    if (before.Length < proof.FileLength || before.Length - proof.FileLength > MaximumProofAdvance ||
                        beforeTicks < proof.LastWriteUtcTicks ||
                        (before.Length == proof.FileLength && beforeTicks != proof.LastWriteUtcTicks))
                        return new LongLifecycleSnapshot();
                    byte[] header = ReadHeader(file, threadId);
                    if (!String.Equals(MakeIdentityToken(before, header), identity, StringComparison.Ordinal))
                        return new LongLifecycleSnapshot();
                    byte[] previousAnchor = ReadAnchor(file, proof.FileLength);
                    if (previousAnchor.Length == 0 || previousAnchor[previousAnchor.Length - 1] != 10 ||
                        !String.Equals(HashBytes(previousAnchor), proof.AnchorDigest, StringComparison.Ordinal))
                        return new LongLifecycleSnapshot();

                    int count = (int)(before.Length - proof.FileLength);
                    long rangeStart = proof.FileLength - proof.TailLength;
                    int rangeLength = proof.TailLength + count;
                    range = new byte[rangeLength];
                    file.Seek(rangeStart, SeekOrigin.Begin); ReadExactly(file, range);
                    if (!String.Equals(HashBytes(range, 0, proof.TailLength), proof.TailDigest, StringComparison.Ordinal))
                        return new LongLifecycleSnapshot();
                    delta = new byte[count];
                    Buffer.BlockCopy(range, proof.TailLength, delta, 0, count);
                    if (count > 0 && delta[count - 1] != 10)
                        return new LongLifecycleSnapshot();
                    string lifecycle = proof.Lifecycle, turn = proof.TurnId;
                    long started = proof.StartedUtcTicks;
                    CodexLongLifecycleReader.ScanForward(delta, threadId, ref lifecycle, ref turn, ref started);
                    check = new byte[rangeLength];
                    file.Seek(rangeStart, SeekOrigin.Begin); ReadExactly(file, check);
                    if (!Same(range, check)) return new LongLifecycleSnapshot();
                    int tailLength = (int)Math.Min((long)ProofTailBytes, before.Length);
                    string tailDigest = HashBytes(range, rangeLength - tailLength, tailLength);
                    byte[] currentAnchor = ReadAnchor(file, before.Length);
                    VerifyStillSelected(handle, normalized, before);
                    if (!Same(header, ReadHeader(file, threadId)) ||
                        !Same(previousAnchor, ReadAnchor(file, proof.FileLength)) ||
                        !Same(currentAnchor, ReadAnchor(file, before.Length)))
                        return new LongLifecycleSnapshot();
                    lock (gate) { if (disposed) return new LongLifecycleSnapshot(); }
                    return new LongLifecycleSnapshot {
                        Ready = true, IdentityToken = identity, Lifecycle = lifecycle, TurnId = turn,
                        StartedUtcTicks = started, FileLength = before.Length, LastWriteUtcTicks = beforeTicks,
                        AnchorDigest = HashBytes(currentAnchor), TailLength = tailLength, TailDigest = tailDigest,
                        FromFileLength = proof.FileLength,
                        DeltaDigest = HashBytes(delta), BytesScanned = count, CheckCount = 1,
                        Issuer = proofIssuer, SourceThreadId = threadId, SourcePath = normalized
                    };
                }
            }
            catch { return new LongLifecycleSnapshot(); }
            finally
            {
                if (range != null) Array.Clear(range, 0, range.Length);
                if (check != null) Array.Clear(check, 0, check.Length);
                if (delta != null) Array.Clear(delta, 0, delta.Length);
            }
        }

        internal static string HashBytes(byte[] bytes)
        {
            using (var hash = System.Security.Cryptography.SHA256.Create())
                return BitConverter.ToString(hash.ComputeHash(bytes)).Replace("-", "");
        }

        internal static string HashBytes(byte[] bytes, int offset, int count)
        {
            using (var hash = System.Security.Cryptography.SHA256.Create())
                return BitConverter.ToString(hash.ComputeHash(bytes, offset, count)).Replace("-", "");
        }

        public LifecyclePrefixSnapshot LifecyclePrefix(string threadId, string path, string identity,
                                                       long prefixLength, long expectedLength, long expectedWriteTicks,
                                                       bool allowGrowth)
        {
            return prefixReader.Snapshot(threadId, path, identity, prefixLength, expectedLength, expectedWriteTicks, allowGrowth);
        }

        public RecentEventSnapshot Snapshot(string threadId, string journalPath)
        {
            string normalized = "";
            bool valid = ValidId(threadId, 128, false);
            if (valid)
            {
                try
                {
                    normalized = Path.GetFullPath(journalPath);
                    valid = normalized.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) &&
                            normalized.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase);
                }
                catch { valid = false; }
            }
            lock (gate)
            {
                Entry entry;
                if (disposed || !valid)
                {
                    if (!String.IsNullOrEmpty(threadId)) entries.Remove(threadId);
                    return new RecentEventSnapshot();
                }
                long now = Stopwatch.GetTimestamp();
                if (!entries.TryGetValue(threadId, out entry) ||
                    !String.Equals(entry.Path, normalized, StringComparison.OrdinalIgnoreCase))
                {
                    if (!entries.ContainsKey(threadId) && entries.Count >= MaximumEntries) EvictOldest();
                    entry = new Entry { Id = threadId, Path = normalized, Generation = ++generation };
                    entries[threadId] = entry;
                }
                entry.Requested = now;
                Schedule();
                long freshnessSeconds = Math.Max(4, 2 * ((entries.Count + EntriesPerPass - 1) / EntriesPerPass));
                bool fresh = entry.Cursor != null && entry.Checked != 0 &&
                             now - entry.Checked <= freshnessSeconds * Stopwatch.Frequency;
                return new RecentEventSnapshot {
                    BaselineReady = fresh,
                    HasEvent = fresh && entry.Cursor.Observed,
                    CheckCount = entry.Checks,
                    IdentityToken = fresh ? entry.Cursor.IdentityToken : "",
                    FileLength = fresh ? entry.Cursor.FileLength : -1,
                    LastWriteUtcTicks = fresh ? entry.Cursor.LastWriteUtcTicks : 0
                };
            }
        }

        private void EvictOldest()
        {
            string oldest = null;
            long when = Int64.MaxValue;
            foreach (KeyValuePair<string, Entry> pair in entries)
            {
                if (pair.Value.Requested < when) { oldest = pair.Key; when = pair.Value.Requested; }
            }
            if (oldest != null) entries.Remove(oldest);
        }

        private void Schedule()
        {
            if (disposed || (worker != null && !worker.IsCompleted)) return;
            worker = Task.Factory.StartNew(Work, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
        }

        private void Work()
        {
            while (true)
            {
                List<Request> batch = new List<Request>();
                lock (gate)
                {
                    if (disposed) return;
                    long cutoff = Stopwatch.GetTimestamp() - IdleSeconds * Stopwatch.Frequency;
                    foreach (string id in new List<string>(entries.Keys))
                        if (entries[id].Requested < cutoff) entries.Remove(id);
                    if (entries.Count == 0) { worker = null; return; }
                    List<string> ids = new List<string>(entries.Keys);
                    ids.Sort(StringComparer.Ordinal);
                    List<string> priority = ids.FindAll(delegate(string id) {
                        Cursor cursor = entries[id].Cursor;
                        return cursor != null && (cursor.Observed || cursor.PendingEvidence);
                    });
                    HashSet<string> chosen = new HashSet<string>(StringComparer.Ordinal);
                    int firstPriority = priority.FindIndex(delegate(string value) { return StringComparer.Ordinal.Compare(value, lastPriority) > 0; });
                    if (firstPriority < 0) firstPriority = 0;
                    int priorityCount = Math.Min(PriorityPerPass, priority.Count);
                    for (int i = 0; i < priorityCount; i++)
                    {
                        string id = priority[(firstPriority + i) % priority.Count];
                        AddRequest(batch, entries[id]); chosen.Add(id); lastPriority = id;
                    }
                    int start = ids.FindIndex(delegate(string value) { return StringComparer.Ordinal.Compare(value, lastVisited) > 0; });
                    if (start < 0) start = 0;
                    for (int i = 0; i < ids.Count && batch.Count < EntriesPerPass; i++)
                    {
                        string id = ids[(start + i) % ids.Count];
                        lastVisited = id;
                        if (chosen.Add(id)) AddRequest(batch, entries[id]);
                    }
                }
                foreach (Request request in batch)
                {
                    lock (gate) { if (disposed) return; }
                    Cursor result = null;
                    try
                    {
                        if (fixtureGate != null) fixtureGate.WaitOne();
                        result = Probe(request);
                    }
                    catch { result = null; }
                    lock (gate)
                    {
                        Entry current;
                        if (!disposed && entries.TryGetValue(request.Id, out current) &&
                            current.Generation == request.Generation &&
                            String.Equals(current.Path, request.Path, StringComparison.OrdinalIgnoreCase))
                        {
                            current.Cursor = result;
                            current.Checked = result == null ? 0 : Stopwatch.GetTimestamp();
                            current.Checks++;
                        }
                    }
                }
                Thread.Sleep(PassDelayMilliseconds);
            }
        }

        private static void AddRequest(List<Request> batch, Entry entry)
        {
            batch.Add(new Request { Id = entry.Id, Path = entry.Path, Generation = entry.Generation,
                                    Cursor = entry.Cursor == null ? null : entry.Cursor.Copy() });
        }

        private Cursor Probe(Request request)
        {
            using (SafeFileHandle handle = OpenRead(request.Path))
            using (FileStream file = new FileStream(handle, FileAccess.Read, 4096, false))
            {
                FileIdentity before = Identify(handle, request.Path);
                byte[] header = ReadHeader(file, request.Id);
                Cursor old = request.Cursor;
                if (old == null)
                {
                    byte[] anchor = ReadAnchor(file, before.Length);
                    bool partial = before.Length > 0 && anchor[anchor.Length - 1] != 10;
                    VerifyStillSelected(handle, request.Path, before);
                    return new Cursor { Volume = before.Volume, IndexHigh = before.IndexHigh, IndexLow = before.IndexLow,
                        Offset = before.Length, WriteStamp = before.WriteStamp, Header = header, Anchor = anchor,
                        Partial = new byte[0], SkipBaselinePartial = partial, IdentityToken = MakeIdentityToken(before, header),
                        FileLength = before.Length, LastWriteUtcTicks = DateTime.FromFileTimeUtc(before.WriteStamp).Ticks };
                }
                if (old.Volume != before.Volume || old.IndexHigh != before.IndexHigh || old.IndexLow != before.IndexLow ||
                    before.Length < old.Offset || before.Length - old.Offset > MaximumAppend ||
                    before.WriteStamp < old.WriteStamp || (before.Length == old.Offset && before.WriteStamp != old.WriteStamp) ||
                    !Same(old.Header, header) || !Same(old.Anchor, ReadAnchor(file, old.Offset))) return null;

                long previousOffset = old.Offset;
                byte[] previousAnchor = old.Anchor;
                long available = before.Length - old.Offset;
                int count = (int)Math.Min(available, BytesPerPass);
                byte[] next = new byte[count];
                file.Seek(old.Offset, SeekOrigin.Begin);
                ReadExactly(file, next);
                old.Offset += count;
                old.WriteStamp = before.WriteStamp;
                if (count > 0)
                {
                    // Preserve a prior valid observation while a later append
                    // is partial or the bounded reader is catching up.
                    bool evidence = old.PendingEvidence || old.Observed;
                    List<byte> partial = new List<byte>(old.Partial);
                    foreach (byte value in next)
                    {
                        if (old.SkipBaselinePartial)
                        {
                            if (value == 10) old.SkipBaselinePartial = false;
                            continue;
                        }
                        if (value == 10)
                        {
                            if (partial.Count == 0) return null;
                            byte[] line = partial.ToArray();
                            if (line.Length > 0 && line[line.Length - 1] == 13) Array.Resize(ref line, line.Length - 1);
                            Metadata metadata = Metadata.Parse(line);
                            if (metadata.Type == "event_msg" && metadata.PayloadType == "item_completed" &&
                                String.Equals(metadata.ThreadId, request.Id, StringComparison.Ordinal) &&
                                ValidTurn(metadata.TurnId)) evidence = true;
                            partial.Clear();
                        }
                        else
                        {
                            if (partial.Count >= MaximumLine) return null;
                            partial.Add(value);
                        }
                    }
                    old.Partial = partial.ToArray();
                    old.PendingEvidence = evidence;
                    if (old.SkipBaselinePartial || old.Partial.Length != 0 || old.Offset != before.Length) old.Observed = false;
                    else { old.Observed = old.Observed || old.PendingEvidence; old.PendingEvidence = false; }
                }
                old.Anchor = ReadAnchor(file, old.Offset);
                FileIdentity after = VerifyStillSelected(handle, request.Path, before);
                if (!Same(previousAnchor, ReadAnchor(file, previousOffset)) || !Same(header, ReadHeader(file, request.Id))) return null;
                old.FileLength = after.Length;
                old.LastWriteUtcTicks = DateTime.FromFileTimeUtc(after.WriteStamp).Ticks;
                if (after.Length > before.Length)
                {
                    old.PendingEvidence = old.PendingEvidence || old.Observed;
                    old.Observed = false;
                }
                return old;
            }
        }

        internal static byte[] ReadHeader(FileStream file, string id)
        {
            file.Seek(0, SeekOrigin.Begin);
            List<byte> bytes = new List<byte>();
            while (bytes.Count < MaximumHeader)
            {
                int value = file.ReadByte();
                if (value < 0) throw new IOException("Incomplete session header.");
                if (value == 10)
                {
                    byte[] result = bytes.ToArray();
                    Metadata metadata = Metadata.Parse(result);
                    if (metadata.Type != "session_meta" || !String.Equals(metadata.PayloadId, id, StringComparison.Ordinal))
                        throw new IOException("Session header mismatch.");
                    return result;
                }
                bytes.Add((byte)value);
            }
            throw new IOException("Session header too long.");
        }

        internal static byte[] ReadAnchor(FileStream file, long offset)
        {
            int count = (int)Math.Min(offset, AnchorLength);
            byte[] data = new byte[count];
            file.Seek(offset - count, SeekOrigin.Begin);
            ReadExactly(file, data);
            return data;
        }

        internal static void ReadExactly(FileStream file, byte[] data)
        {
            int offset = 0;
            while (offset < data.Length)
            {
                int count = file.Read(data, offset, data.Length - offset);
                if (count <= 0) throw new IOException("Incomplete read.");
                offset += count;
            }
        }

        internal static bool Same(byte[] first, byte[] second)
        {
            if (first == null || second == null || first.Length != second.Length) return false;
            for (int i = 0; i < first.Length; i++) if (first[i] != second[i]) return false;
            return true;
        }

        internal static bool ValidId(string value, int maximum, bool colon)
        {
            if (String.IsNullOrEmpty(value) || value.Length > maximum) return false;
            foreach (char c in value)
                if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                      (c >= '0' && c <= '9') || c == '-' || c == '_' || (colon && c == ':'))) return false;
            return true;
        }

        internal static bool ValidTurn(string value)
        {
            if (String.IsNullOrWhiteSpace(value)) return false;
            foreach (char c in value) if (Char.IsControl(c)) return false;
            try { return new UTF8Encoding(false, true).GetByteCount(value) <= 256; }
            catch (EncoderFallbackException) { return false; }
        }

        private const uint GenericRead = 0x80000000;
        private const uint ShareReadWriteDelete = 0x00000007;
        private const uint OpenExisting = 3;
        private const uint OpenReparsePoint = 0x00200000;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security,
                                                        uint creation, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out ByHandleInfo info);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern uint GetFinalPathNameByHandle(SafeFileHandle handle, StringBuilder path, uint length, uint flags);

        [StructLayout(LayoutKind.Sequential)]
        private struct ByHandleInfo
        {
            public uint Attributes, CreationLow, CreationHigh, AccessLow, AccessHigh, WriteLow, WriteHigh;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }

        internal sealed class FileIdentity
        {
            public uint Volume, IndexHigh, IndexLow;
            public long Length, WriteStamp;
        }

        internal static SafeFileHandle OpenRead(string path)
        {
            SafeFileHandle handle = CreateFile(path, GenericRead, ShareReadWriteDelete, IntPtr.Zero, OpenExisting,
                                               OpenReparsePoint, IntPtr.Zero);
            if (handle == null || handle.IsInvalid) { if (handle != null) handle.Dispose(); throw new IOException("Unavailable source."); }
            return handle;
        }

        internal static FileIdentity Identify(SafeFileHandle handle, string expectedPath)
        {
            ByHandleInfo info;
            if (!GetFileInformationByHandle(handle, out info) || (info.Attributes & 0x410) != 0 ||
                (info.IndexHigh == 0 && info.IndexLow == 0)) throw new IOException("Unsupported source identity.");
            StringBuilder path = new StringBuilder(32768);
            uint count = GetFinalPathNameByHandle(handle, path, (uint)path.Capacity, 0);
            if (count == 0 || count >= path.Capacity) throw new IOException("Unavailable source path.");
            string final = path.ToString();
            if (final.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) final = @"\\" + final.Substring(8);
            else if (final.StartsWith(@"\\?\", StringComparison.OrdinalIgnoreCase)) final = final.Substring(4);
            if (!String.Equals(Path.GetFullPath(final), expectedPath, StringComparison.OrdinalIgnoreCase))
                throw new IOException("Source path changed.");
            ulong length = ((ulong)info.SizeHigh << 32) | info.SizeLow;
            if (length > Int64.MaxValue) throw new IOException("Unsupported source size.");
            return new FileIdentity { Volume = info.Volume, IndexHigh = info.IndexHigh, IndexLow = info.IndexLow,
                Length = (long)length, WriteStamp = unchecked((long)(((ulong)info.WriteHigh << 32) | info.WriteLow)) };
        }

        internal static FileIdentity VerifyStillSelected(SafeFileHandle handle, string path, FileIdentity before)
        {
            FileIdentity after = Identify(handle, path);
            if (after.Volume != before.Volume || after.IndexHigh != before.IndexHigh || after.IndexLow != before.IndexLow ||
                after.Length < before.Length || (after.Length == before.Length && after.WriteStamp != before.WriteStamp))
                throw new IOException("Source changed during read.");
            using (SafeFileHandle selected = OpenRead(path))
            {
                FileIdentity actual = Identify(selected, path);
                if (actual.Volume != after.Volume || actual.IndexHigh != after.IndexHigh || actual.IndexLow != after.IndexLow)
                    throw new IOException("Source was replaced.");
            }
            return after;
        }

        public void Dispose() { lock (gate) { disposed = true; entries.Clear(); } longReader.Dispose(); prefixReader.Dispose(); }

        // The rollout reader uses this same strict parser before trusting a
        // parent relationship. Duplicate keys make identity ambiguous.
        public static bool HeaderHasUniqueKeys(string json)
        {
            try { Metadata.Parse(new UTF8Encoding(false, true).GetBytes(json)); return true; }
            catch { return false; }
        }

        public static string CaptureHeaderIdentity(string journalPath, string threadId)
        {
            return CaptureMatchingHeaderIdentity(journalPath, threadId, null);
        }


        // Diagnostic events must not use an ambiguous JSON object: standard
        // deserializers can silently choose one of several duplicate keys.
        public static bool IsUnambiguousJsonObject(string value)
        {
            try { return Metadata.IsUnambiguousObject(value); }
            catch { return false; }
        }

        public static string CaptureMatchingHeaderIdentity(string journalPath, string threadId, byte[] expectedHeader)
        {
            try
            {
                string normalized=Path.GetFullPath(journalPath);
                using (SafeFileHandle handle=OpenRead(normalized))
                using (FileStream file=new FileStream(handle,FileAccess.Read,4096,false))
                {
                    FileIdentity identity=Identify(handle,normalized);
                    byte[] header=ReadHeader(file,threadId);
                    if (expectedHeader != null && !Same(header, expectedHeader)) return "";
                    VerifyStillSelected(handle,normalized,identity);
                    return MakeIdentityToken(identity,header);
                }
            }
            catch { return ""; }
        }

        internal static string MakeIdentityToken(FileIdentity identity,byte[] header)
        {
            using (var hash=System.Security.Cryptography.SHA256.Create())
                return identity.Volume.ToString("X8")+identity.IndexHigh.ToString("X8")+identity.IndexLow.ToString("X8")+
                       BitConverter.ToString(hash.ComputeHash(header)).Replace("-","");
        }

        // A strict, bounded JSON reader retains only lifecycle routing fields.
        // It neither returns nor logs arbitrary strings from the journal.
        internal sealed class Metadata
        {
            public string Type = "", PayloadType = "", ThreadId = "", TurnId = "", PayloadId = "", Timestamp = "";
            private bool payloadObject;
            private readonly string text;
            private int at, values;

            private Metadata(string text) { this.text = text; }
            public static bool IsUnambiguousObject(string value)
            {
                if (String.IsNullOrEmpty(value) || Encoding.UTF8.GetByteCount(value) > 2097152) return false;
                Metadata parser = new Metadata(value);
                parser.Space(); parser.Object(0, 0); parser.Space();
                return parser.at == value.Length;
            }
            public static Metadata Parse(byte[] data)
            {
                return Parse(data, MaximumLine);
            }
            internal static Metadata Parse(byte[] data, int maximumBytes)
            {
                if (data.Length == 0 || data.Length > maximumBytes) throw new FormatException();
                string text = new UTF8Encoding(false, true).GetString(data);
                Metadata parser = new Metadata(text);
                parser.Space(); parser.Object(0, 1); parser.Space();
                if (parser.at != text.Length || String.IsNullOrEmpty(parser.Type)) throw new FormatException();
                if ((parser.Type == "event_msg" || parser.Type == "session_meta") && !parser.payloadObject) throw new FormatException();
                if (parser.Type == "event_msg" && String.IsNullOrEmpty(parser.PayloadType)) throw new FormatException();
                if (parser.Type == "event_msg" && parser.PayloadType == "item_completed" &&
                    (!ValidId(parser.ThreadId, 128, false) || !ValidTurn(parser.TurnId))) throw new FormatException();
                return parser;
            }

            private void Space() { while (at < text.Length && (text[at] == ' ' || text[at] == '\t' || text[at] == '\r' || text[at] == '\n')) at++; }
            private void Require(char expected) { if (at >= text.Length || text[at++] != expected) throw new FormatException(); }
            private void Object(int depth, int scope)
            {
                if (depth > 32) throw new FormatException();
                Require('{'); Space();
                HashSet<string> keys = new HashSet<string>(StringComparer.Ordinal);
                if (at < text.Length && text[at] == '}') { at++; return; }
                while (true)
                {
                    string key = ReadString(true); if (!keys.Add(key)) throw new FormatException();
                    Space(); Require(':'); Space();
                    if (scope == 1 && key == "payload" && at < text.Length && text[at] == '{') { payloadObject = true; Object(depth + 1, 2); }
                    else if (((scope == 1 && (key == "type" || key == "timestamp")) || (scope == 2 && (key == "type" || key == "thread_id" || key == "turn_id" || key == "id"))) && at < text.Length && text[at] == '"')
                    {
                        string value = ReadString(true);
                        if (scope == 1 && key == "type") Type = value;
                        else if (scope == 1) Timestamp = value;
                        else if (key == "type") PayloadType = value;
                        else if (key == "thread_id") ThreadId = value;
                        else if (key == "turn_id") TurnId = value;
                        else PayloadId = value;
                    }
                    else Value(depth + 1);
                    Space();
                    if (at < text.Length && text[at] == '}') { at++; return; }
                    Require(','); Space();
                }
            }
            private void Array(int depth)
            {
                if (depth > 32) throw new FormatException();
                Require('['); Space();
                if (at < text.Length && text[at] == ']') { at++; return; }
                while (true) { Value(depth + 1); Space(); if (at < text.Length && text[at] == ']') { at++; return; } Require(','); Space(); }
            }
            private void Value(int depth)
            {
                if (++values > 100000 || depth > 32 || at >= text.Length) throw new FormatException();
                char c = text[at];
                if (c == '{') { Object(depth, 0); return; }
                if (c == '[') { Array(depth); return; }
                if (c == '"') { ReadString(false); return; }
                if (c == 't') { Literal("true"); return; }
                if (c == 'f') { Literal("false"); return; }
                if (c == 'n') { Literal("null"); return; }
                Number();
            }
            private void Literal(string value)
            {
                if (at + value.Length > text.Length || String.CompareOrdinal(text, at, value, 0, value.Length) != 0) throw new FormatException();
                at += value.Length;
            }
            private void Number()
            {
                if (at < text.Length && text[at] == '-') at++;
                if (at >= text.Length) throw new FormatException();
                if (text[at] == '0') at++;
                else { if (text[at] < '1' || text[at] > '9') throw new FormatException(); while (at < text.Length && text[at] >= '0' && text[at] <= '9') at++; }
                if (at < text.Length && text[at] == '.') { at++; Digits(); }
                if (at < text.Length && (text[at] == 'e' || text[at] == 'E')) { at++; if (at < text.Length && (text[at] == '+' || text[at] == '-')) at++; Digits(); }
            }
            private void Digits()
            {
                int start = at; while (at < text.Length && text[at] >= '0' && text[at] <= '9') at++;
                if (at == start) throw new FormatException();
            }
            private string ReadString(bool retain)
            {
                Require('"'); StringBuilder result = retain ? new StringBuilder() : null;
                while (at < text.Length)
                {
                    char c = text[at++];
                    if (c == '"') return retain ? result.ToString() : "";
                    if (c < 32) throw new FormatException();
                    if (c == '\\')
                    {
                        if (at >= text.Length) throw new FormatException();
                        c = text[at++];
                        if (c == 'u')
                        {
                            if (at + 4 > text.Length) throw new FormatException();
                            int code = 0;
                            for (int i = 0; i < 4; i++)
                            {
                                char h = text[at++]; int digit = h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : h >= 'A' && h <= 'F' ? h - 'A' + 10 : -1;
                                if (digit < 0) throw new FormatException(); code = code * 16 + digit;
                            }
                            c = (char)code;
                        }
                        else if (c == 'b') c = '\b'; else if (c == 'f') c = '\f'; else if (c == 'n') c = '\n';
                        else if (c == 'r') c = '\r'; else if (c == 't') c = '\t';
                        else if (c != '"' && c != '\\' && c != '/') throw new FormatException();
                    }
                    if (retain) { if (result.Length >= 1024) throw new FormatException(); result.Append(c); }
                }
                throw new FormatException();
            }
        }
    }

    // A single fair worker compares complete observed prefixes without ever
    // copying journal contents to the UI or rereading them on every poll.
    internal sealed class CodexLifecyclePrefixReader : IDisposable
    {
        private const int BlockBytes = 1048576;
        private const int MaximumEntries = 128;
        private const long MaximumPrefix = 128L * 1024 * 1024;
        private const int IdleSeconds = 30;
        private readonly object gate = new object();
        private readonly string root;
        private readonly WaitHandle fixtureGate;
        private readonly ManualResetEvent stopped = new ManualResetEvent(false);
        private readonly Dictionary<string, Entry> entries = new Dictionary<string, Entry>(StringComparer.Ordinal);
        private Task worker;
        private bool disposed;
        private long generation;
        private string lastVisited = "";

        private sealed class Entry
        {
            public string Id, Path, Identity;
            public long PrefixLength, ExpectedLength, ExpectedTicks, Generation, Requested, Scanned;
            public bool AllowGrowth, Invalid;
            public Cursor Cursor;
            public string Digest;
        }

        private sealed class Cursor
        {
            public long Position, LastLength, LastWrite;
            public bool Verifying;
            public byte[] Header, EndAnchor, FirstHash = new byte[32], VerifyHash = new byte[32];
        }

        public CodexLifecyclePrefixReader(string root, WaitHandle fixtureGate)
        {
            this.root = root;
            this.fixtureGate = fixtureGate;
        }

        public LifecyclePrefixSnapshot Snapshot(string id, string path, string identity, long prefixLength,
                                                long expectedLength, long expectedTicks, bool allowGrowth)
        {
            string normalized;
            if (!CodexRecentEventObserver.ValidId(id, 128, false) || String.IsNullOrEmpty(identity) ||
                prefixLength <= 0 || prefixLength > expectedLength || prefixLength > MaximumPrefix || expectedTicks <= 0)
                return new LifecyclePrefixSnapshot { Invalid = true };
            try {
                normalized = Path.GetFullPath(path);
                if (!normalized.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) ||
                    !normalized.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase)) return new LifecyclePrefixSnapshot { Invalid = true };
            } catch { return new LifecyclePrefixSnapshot { Invalid = true }; }
            lock (gate)
            {
                if (disposed) return new LifecyclePrefixSnapshot { Invalid = true };
                Entry entry;
                if (!entries.TryGetValue(id, out entry) || !String.Equals(entry.Path, normalized, StringComparison.OrdinalIgnoreCase) ||
                    !String.Equals(entry.Identity, identity, StringComparison.Ordinal) || entry.PrefixLength != prefixLength ||
                    entry.ExpectedLength != expectedLength || entry.ExpectedTicks != expectedTicks || entry.AllowGrowth != allowGrowth)
                {
                    if (!entries.ContainsKey(id) && entries.Count >= MaximumEntries)
                    {
                        string oldest = null; long requested = Int64.MaxValue;
                        foreach (KeyValuePair<string, Entry> item in entries)
                            if ((item.Value.Digest != null || item.Value.Invalid) && item.Value.Requested < requested)
                            { oldest = item.Key; requested = item.Value.Requested; }
                        if (oldest == null) return new LifecyclePrefixSnapshot { Invalid = true };
                        entries.Remove(oldest);
                    }
                    entry = new Entry { Id=id, Path=normalized, Identity=identity, PrefixLength=prefixLength,
                        ExpectedLength=expectedLength, ExpectedTicks=expectedTicks, AllowGrowth=allowGrowth, Generation=++generation };
                    entries[id] = entry;
                }
                entry.Requested = Stopwatch.GetTimestamp();
                if (entry.Digest == null && !entry.Invalid && (worker == null || worker.IsCompleted))
                    worker = Task.Factory.StartNew(Work, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
                return new LifecyclePrefixSnapshot { Ready=entry.Digest != null, Invalid=entry.Invalid,
                    Digest=entry.Digest, BytesScanned=entry.Scanned,
                    ValidatedLength=entry.Digest != null && entry.Cursor != null ? entry.Cursor.LastLength : -1,
                    ValidatedWriteTicks=entry.Digest != null && entry.Cursor != null ? DateTime.FromFileTimeUtc(entry.Cursor.LastWrite).Ticks : 0 };
            }
        }

        private void Work()
        {
            while (true)
            {
                Entry selected;
                lock (gate)
                {
                    if (disposed) return;
                    long cutoff = Stopwatch.GetTimestamp() - IdleSeconds * Stopwatch.Frequency;
                    foreach (string id in new List<string>(entries.Keys)) if (entries[id].Requested < cutoff) entries.Remove(id);
                    List<string> pending = new List<string>();
                    foreach (KeyValuePair<string, Entry> item in entries)
                        if (!item.Value.Invalid && item.Value.Digest == null) pending.Add(item.Key);
                    if (pending.Count == 0) { worker = null; return; }
                    pending.Sort(StringComparer.Ordinal);
                    int next = pending.FindIndex(delegate(string id) { return StringComparer.Ordinal.Compare(id, lastVisited) > 0; });
                    if (next < 0) next = 0;
                    lastVisited = pending[next]; selected = entries[lastVisited];
                }
                if (fixtureGate != null && WaitHandle.WaitAny(new WaitHandle[] { fixtureGate, stopped }) != 0) return;
                Cursor cursor = selected.Cursor;
                string digest = null; bool invalid = false;
                try { digest = Advance(selected, ref cursor); }
                catch { invalid = true; cursor = null; }
                lock (gate)
                {
                    Entry current;
                    if (!disposed && entries.TryGetValue(selected.Id, out current) && current.Generation == selected.Generation)
                    {
                        current.Cursor = cursor;
                        current.Scanned = cursor == null ? 0 : (cursor.Verifying ? current.PrefixLength + cursor.Position : cursor.Position);
                        current.Invalid = invalid;
                        current.Digest = digest;
                    }
                }
                if (stopped.WaitOne(15)) return;
            }
        }

        private static string Advance(Entry entry, ref Cursor cursor)
        {
            using (SafeFileHandle handle = CodexRecentEventObserver.OpenRead(entry.Path))
            using (FileStream file = new FileStream(handle, FileAccess.Read, 4096, false))
            {
                CodexRecentEventObserver.FileIdentity before = CodexRecentEventObserver.Identify(handle, entry.Path);
                byte[] header = CodexRecentEventObserver.ReadHeader(file, entry.Id);
                if (!String.Equals(CodexRecentEventObserver.MakeIdentityToken(before, header), entry.Identity, StringComparison.Ordinal))
                    throw new IOException("Lifecycle source identity changed.");
                long ticks = DateTime.FromFileTimeUtc(before.WriteStamp).Ticks;
                if (cursor == null)
                {
                    if (before.Length != entry.ExpectedLength || ticks != entry.ExpectedTicks) throw new IOException("Lifecycle source version changed.");
                    cursor = new Cursor { Header=header, EndAnchor=CodexRecentEventObserver.ReadAnchor(file, entry.PrefixLength),
                        LastLength=before.Length, LastWrite=before.WriteStamp };
                }
                else if (before.Length < cursor.LastLength || before.WriteStamp < cursor.LastWrite ||
                         (before.Length == cursor.LastLength && before.WriteStamp != cursor.LastWrite) ||
                         !CodexRecentEventObserver.Same(cursor.Header, header) ||
                         !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, entry.PrefixLength)))
                    throw new IOException("Lifecycle source prefix changed.");
                if (!entry.AllowGrowth && (before.Length != entry.ExpectedLength || ticks != entry.ExpectedTicks))
                    throw new IOException("Lifecycle source version changed.");
                int count = (int)Math.Min(entry.PrefixLength - cursor.Position, BlockBytes);
                if (count <= 0) throw new IOException("Invalid lifecycle proof position.");
                byte[] block = new byte[count]; file.Seek(cursor.Position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, block);
                byte[] check = new byte[count]; file.Seek(cursor.Position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, check);
                if (!CodexRecentEventObserver.Same(block, check)) throw new IOException("Lifecycle source changed during read.");
                if (cursor.Verifying) cursor.VerifyHash = FoldHash(cursor.VerifyHash, block);
                else cursor.FirstHash = FoldHash(cursor.FirstHash, block);
                cursor.Position += count;
                CodexRecentEventObserver.FileIdentity after = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                if ((!entry.AllowGrowth && (after.Length != before.Length || after.WriteStamp != before.WriteStamp)) ||
                    !CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                    !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, entry.PrefixLength)))
                    throw new IOException("Lifecycle source changed during proof.");
                cursor.LastLength = after.Length; cursor.LastWrite = after.WriteStamp;
                if (cursor.Position < entry.PrefixLength) return null;
                if (!cursor.Verifying) { cursor.Verifying = true; cursor.Position = 0; return null; }
                if (!CodexRecentEventObserver.Same(cursor.FirstHash, cursor.VerifyHash)) throw new IOException("Lifecycle source prefix changed.");
                return BitConverter.ToString(cursor.FirstHash).Replace("-", "");
            }
        }

        private static byte[] FoldHash(byte[] prior, byte[] block)
        {
            byte[] combined = new byte[prior.Length + block.Length];
            Buffer.BlockCopy(prior, 0, combined, 0, prior.Length);
            Buffer.BlockCopy(block, 0, combined, prior.Length, block.Length);
            using (var hash = System.Security.Cryptography.SHA256.Create()) return hash.ComputeHash(combined);
        }

        public void Dispose() { lock (gate) { disposed = true; entries.Clear(); } stopped.Set(); }
    }

    // Cold sessions can have an in-progress turn whose start is well outside
    // the usual tail. This worker searches backwards in bounded slices; it
    // never blocks snapshots, and only publishes after reconciling new writes.
    internal sealed class CodexLongLifecycleReader : IDisposable
    {
        private const int BlockBytes = 262144;
        private const int MaximumLine = 8388608;
        private const int ProofTailBytes = 8388608;
        private const int MaximumProofBlocks = 4096;
        private const int MaximumEntries = 64;
        private const long MaximumRetainedBytes = 16777216;
        private const int IdleSeconds = 30;
        private readonly object gate = new object();
        private readonly string root;
        private readonly WaitHandle fixtureGate;
        private readonly ManualResetEvent stopped = new ManualResetEvent(false);
        private readonly Dictionary<string, Entry> entries = new Dictionary<string, Entry>(StringComparer.Ordinal);
        private Task worker;
        private bool disposed;
        private long generation;
        private string lastVisited = "";

        private sealed class Entry
        {
            public string Id, Path, Identity;
            public long Generation, Requested, Checked, Scanned, Checks;
            public Cursor Cursor;
            public LongLifecycleSnapshot Result;
        }

        private sealed class ProofBlock
        {
            public long Offset;
            public int Count;
            public string Digest;
        }

        private sealed class Cursor
        {
            public long End, Position, VerifyPosition, LastLength, LastWrite, Scanned;
            public long InitialEnd, RecheckPosition, RecheckCutoff, RecheckWrite;
            public byte[] Header, EndAnchor, PositionAnchor, Carry = new byte[0];
            public byte[] ScanHash = new byte[32], VerifyHash = new byte[32];
            public byte[] RecheckHash = new byte[32];
            public string RecheckTailDigest;
            public readonly List<ProofBlock> AppendedBlocks = new List<ProofBlock>();
            public int RecheckBlock;
            public readonly Dictionary<string, string> Terminals = new Dictionary<string, string>(StringComparer.Ordinal);
            public bool Found, Verified, Exhausted, CatchingUp, Rechecking;
            public string Turn = "", Lifecycle = "";
            public long StartedTicks;
        }

        public CodexLongLifecycleReader(string root, WaitHandle fixtureGate)
        {
            this.root = root;
            this.fixtureGate = fixtureGate;
        }

        public LongLifecycleSnapshot Snapshot(string id, string path, string identity)
        {
            string normalized;
            if (!CodexRecentEventObserver.ValidId(id, 128, false) || String.IsNullOrEmpty(identity)) return new LongLifecycleSnapshot();
            try {
                normalized = Path.GetFullPath(path);
                if (!normalized.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) ||
                    !normalized.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase)) return new LongLifecycleSnapshot();
            } catch { return new LongLifecycleSnapshot(); }
            lock (gate)
            {
                if (disposed) return new LongLifecycleSnapshot();
                Entry entry;
                if (!entries.TryGetValue(id, out entry) || !String.Equals(entry.Path, normalized, StringComparison.OrdinalIgnoreCase) ||
                    !String.Equals(entry.Identity, identity, StringComparison.Ordinal))
                {
                    if (!entries.ContainsKey(id) && entries.Count >= MaximumEntries)
                    {
                        string oldest = null; long requested = Int64.MaxValue;
                        foreach (KeyValuePair<string, Entry> item in entries)
                            if (item.Value.Result != null && item.Value.Requested < requested) { oldest = item.Key; requested = item.Value.Requested; }
                        if (oldest == null) return new LongLifecycleSnapshot();
                        entries.Remove(oldest);
                    }
                    entry = new Entry { Id = id, Path = normalized, Identity = identity, Generation = ++generation };
                    entries[id] = entry;
                }
                entry.Requested = Stopwatch.GetTimestamp();
                if (worker == null || worker.IsCompleted)
                    worker = Task.Factory.StartNew(Work, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
                LongLifecycleSnapshot result = entry.Result;
                if (result == null) return new LongLifecycleSnapshot { BytesScanned = entry.Scanned, CheckCount = entry.Checks };
                return new LongLifecycleSnapshot { Ready = true, IdentityToken = result.IdentityToken, Lifecycle = result.Lifecycle,
                    TurnId = result.TurnId, StartedUtcTicks = result.StartedUtcTicks, FileLength = result.FileLength,
                    LastWriteUtcTicks = result.LastWriteUtcTicks, AnchorDigest = result.AnchorDigest,
                    TailLength = result.TailLength, TailDigest = result.TailDigest,
                    FromFileLength = -1, DeltaDigest = "", BytesScanned = entry.Scanned, CheckCount = entry.Checks };
            }
        }

        private void Work()
        {
            while (true)
            {
                Entry selected = null;
                lock (gate)
                {
                    if (disposed) return;
                    long now = Stopwatch.GetTimestamp();
                    long cutoff = now - IdleSeconds * Stopwatch.Frequency;
                    foreach (string id in new List<string>(entries.Keys))
                    {
                        if (entries[id].Requested < cutoff) entries.Remove(id);
                    }
                    if (entries.Count == 0) { worker = null; return; }
                    List<string> ids = new List<string>();
                    foreach (KeyValuePair<string, Entry> item in entries)
                    {
                        if (item.Value.Checked == 0 || item.Value.Requested > item.Value.Checked ||
                            (item.Value.Cursor != null && !item.Value.Cursor.Exhausted &&
                             (!item.Value.Cursor.Found || !item.Value.Cursor.Verified || item.Value.Cursor.CatchingUp)))
                            ids.Add(item.Key);
                    }
                    if (ids.Count == 0) { worker = null; return; }
                    if (ids.Count > 0)
                    {
                        ids.Sort(StringComparer.Ordinal);
                        int index = ids.FindIndex(delegate(string id) { return StringComparer.Ordinal.Compare(id, lastVisited) > 0; });
                        if (index < 0) index = 0;
                        lastVisited = ids[index]; selected = entries[lastVisited];
                    }
                }
                if (selected == null) { if (stopped.WaitOne(15)) return; continue; }
                if (fixtureGate != null && WaitHandle.WaitAny(new WaitHandle[] { fixtureGate, stopped }) != 0) return;
                Cursor cursor = selected.Cursor;
                LongLifecycleSnapshot result = null;
                try { result = Advance(selected, ref cursor); }
                catch { cursor = null; }
                lock (gate)
                {
                    Entry current;
                    if (!disposed && entries.TryGetValue(selected.Id, out current) && current.Generation == selected.Generation)
                    {
                        long retained = cursor == null ? 0 : cursor.Carry.Length;
                        foreach (Entry other in entries.Values)
                            if (!Object.ReferenceEquals(other, current) && other.Cursor != null)
                                retained += other.Cursor.Carry.Length;
                        if (retained > MaximumRetainedBytes) { cursor = null; result = null; }
                        current.Cursor = cursor;
                        current.Scanned = cursor == null ? 0 : cursor.Scanned;
                        // Keep the last verified prefix while the worker
                        // checks a later one. Consumers must still advance
                        // it against the selected file before using it.
                        if (result != null || cursor == null) current.Result = result;
                        current.Checked = Stopwatch.GetTimestamp();
                        current.Checks++;
                    }
                }
                if (stopped.WaitOne(15)) return;
            }
        }

        private static LongLifecycleSnapshot Advance(Entry entry, ref Cursor cursor)
        {
            using (SafeFileHandle handle = CodexRecentEventObserver.OpenRead(entry.Path))
            using (FileStream file = new FileStream(handle, FileAccess.Read, 4096, false))
            {
                CodexRecentEventObserver.FileIdentity before = CodexRecentEventObserver.Identify(handle, entry.Path);
                byte[] header = CodexRecentEventObserver.ReadHeader(file, entry.Id);
                string identity = CodexRecentEventObserver.MakeIdentityToken(before, header);
                if (!String.Equals(identity, entry.Identity, StringComparison.Ordinal)) { cursor = null; return null; }
                if (cursor == null)
                {
                    byte[] endAnchor = CodexRecentEventObserver.ReadAnchor(file, before.Length);
                    if (endAnchor.Length == 0 || endAnchor[endAnchor.Length - 1] != 10) return null;
                    CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                    cursor = new Cursor { End = before.Length, InitialEnd = before.Length, Position = before.Length, VerifyPosition = before.Length, LastLength = before.Length,
                        LastWrite = before.WriteStamp, Header = header, EndAnchor = endAnchor, PositionAnchor = endAnchor };
                    return null;
                }
                if (before.Length < cursor.End || before.Length < cursor.LastLength || before.WriteStamp < cursor.LastWrite ||
                    (before.Length == cursor.LastLength && before.WriteStamp != cursor.LastWrite) ||
                    !CodexRecentEventObserver.Same(cursor.Header, header) ||
                    !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.End)) ||
                    !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                { cursor = null; return null; }
                cursor.LastLength = before.Length; cursor.LastWrite = before.WriteStamp;
                if (cursor.Exhausted) { if (before.Length != cursor.End) cursor = null; return null; }
                if (!cursor.Found)
                {
                    int count = (int)Math.Min(cursor.Position, BlockBytes);
                    if (count == 0) { cursor.Exhausted = true; return null; }
                    long position = cursor.Position - count;
                    byte[] block = new byte[count]; file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, block);
                    byte[] check = new byte[count]; file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, check);
                    if (!CodexRecentEventObserver.Same(block, check)) { cursor = null; return null; }
                    cursor.ScanHash = FoldHash(cursor.ScanHash, block);
                    ScanBackward(cursor, block, position == 0, entry.Id);
                    cursor.Position = position; cursor.PositionAnchor = CodexRecentEventObserver.ReadAnchor(file, position);
                    cursor.Scanned += count;
                }
                if (!cursor.Found)
                {
                    CodexRecentEventObserver.FileIdentity after = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                    if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                        !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.End)) ||
                        !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                    { cursor = null; return null; }
                    cursor.LastLength = after.Length; cursor.LastWrite = after.WriteStamp;
                    return null;
                }
                if (!cursor.Verified)
                {
                    int count = (int)Math.Min(cursor.VerifyPosition - cursor.Position, BlockBytes);
                    if (count <= 0) { cursor = null; return null; }
                    long position = cursor.VerifyPosition - count;
                    byte[] block = new byte[count]; file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, block);
                    byte[] check = new byte[count]; file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, check);
                    if (!CodexRecentEventObserver.Same(block, check)) { cursor = null; return null; }
                    byte[] next = FoldHash(cursor.VerifyHash, block);
                    CodexRecentEventObserver.FileIdentity after = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                    if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                        !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.End)) ||
                        !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                    { cursor = null; return null; }
                    cursor.VerifyHash = next; cursor.VerifyPosition = position;
                    cursor.LastLength = after.Length; cursor.LastWrite = after.WriteStamp;
                    if (position == cursor.Position)
                    {
                        if (!CodexRecentEventObserver.Same(cursor.ScanHash, cursor.VerifyHash)) { cursor = null; return null; }
                        cursor.Verified = true;
                    }
                    return null;
                }
                if (cursor.Rechecking)
                {
                    // Recheck the original proof and every appended slice
                    // before publishing the sampled prefix.
                    if (cursor.RecheckPosition > cursor.Position)
                    {
                        int count = (int)Math.Min(cursor.RecheckPosition - cursor.Position, BlockBytes);
                        long position = cursor.RecheckPosition - count;
                        byte[] block = new byte[count], check = new byte[count];
                        file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, block);
                        file.Seek(position, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, check);
                        if (!CodexRecentEventObserver.Same(block, check)) { cursor = null; return null; }
                        byte[] next = FoldHash(cursor.RecheckHash, block);
                        CodexRecentEventObserver.FileIdentity after = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                        if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                            !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.RecheckCutoff)) ||
                            !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                        { cursor = null; return null; }
                        cursor.RecheckHash = next; cursor.RecheckPosition = position;
                        cursor.LastLength = after.Length; cursor.LastWrite = after.WriteStamp;
                        if (position == cursor.Position && !CodexRecentEventObserver.Same(cursor.ScanHash, cursor.RecheckHash))
                        { cursor = null; return null; }
                        return null;
                    }
                    if (cursor.RecheckBlock < cursor.AppendedBlocks.Count)
                    {
                        ProofBlock part = cursor.AppendedBlocks[cursor.RecheckBlock];
                        byte[] block = new byte[part.Count], check = new byte[part.Count];
                        file.Seek(part.Offset, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, block);
                        file.Seek(part.Offset, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, check);
                        if (!CodexRecentEventObserver.Same(block, check) ||
                            !String.Equals(CodexRecentEventObserver.HashBytes(block), part.Digest, StringComparison.Ordinal))
                        { cursor = null; return null; }
                        CodexRecentEventObserver.FileIdentity after = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                        if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                            !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.RecheckCutoff)) ||
                            !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                        { cursor = null; return null; }
                        cursor.RecheckBlock++; cursor.LastLength = after.Length; cursor.LastWrite = after.WriteStamp;
                        return null;
                    }
                    int tailLength = (int)Math.Min((long)ProofTailBytes, cursor.RecheckCutoff);
                    byte[] proofTail = new byte[tailLength], proofTailCheck = new byte[tailLength];
                    string tailDigest;
                    byte[] rebasedHash = new byte[32];
                    try
                    {
                        file.Seek(cursor.RecheckCutoff - tailLength, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, proofTail);
                        file.Seek(cursor.RecheckCutoff - tailLength, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, proofTailCheck);
                        if (!CodexRecentEventObserver.Same(proofTail, proofTailCheck)) { cursor = null; return null; }
                        tailDigest = CodexRecentEventObserver.HashBytes(proofTail);
                        if (!String.Equals(tailDigest, cursor.RecheckTailDigest, StringComparison.Ordinal))
                        { cursor = null; return null; }
                        for (int end = tailLength; end > 0;)
                        {
                            int count = Math.Min(BlockBytes, end), position = end - count;
                            byte[] block = new byte[count];
                            Buffer.BlockCopy(proofTail, position, block, 0, count);
                            rebasedHash = FoldHash(rebasedHash, block);
                            Array.Clear(block, 0, block.Length);
                            end = position;
                        }
                    }
                    finally { Array.Clear(proofTail, 0, proofTail.Length); Array.Clear(proofTailCheck, 0, proofTailCheck.Length); }
                    long rebasedPosition = cursor.RecheckCutoff - tailLength;
                    byte[] rebasedAnchor = CodexRecentEventObserver.ReadAnchor(file, rebasedPosition);
                    byte[] currentAnchor = CodexRecentEventObserver.ReadAnchor(file, cursor.RecheckCutoff);
                    CodexRecentEventObserver.FileIdentity final = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                    if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                        !CodexRecentEventObserver.Same(cursor.EndAnchor, currentAnchor) ||
                        !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)) ||
                        !CodexRecentEventObserver.Same(rebasedAnchor, CodexRecentEventObserver.ReadAnchor(file, rebasedPosition)) ||
                        !CodexRecentEventObserver.Same(currentAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.RecheckCutoff)))
                    { cursor = null; return null; }
                    // The published eight-MiB tail becomes the bounded base
                    // for the next incremental proof; already verified
                    // appended blocks need not accumulate for the session.
                    cursor.InitialEnd = cursor.RecheckCutoff; cursor.Position = rebasedPosition;
                    cursor.PositionAnchor = rebasedAnchor; cursor.ScanHash = rebasedHash;
                    cursor.AppendedBlocks.Clear();
                    cursor.LastLength = final.Length; cursor.LastWrite = final.WriteStamp;
                    cursor.Rechecking = false; cursor.CatchingUp = false;
                    return new LongLifecycleSnapshot { Ready = true, IdentityToken = identity, Lifecycle = cursor.Lifecycle, TurnId = cursor.Turn,
                        StartedUtcTicks = cursor.StartedTicks, FileLength = cursor.RecheckCutoff,
                        LastWriteUtcTicks = DateTime.FromFileTimeUtc(cursor.RecheckWrite).Ticks,
                        AnchorDigest = CodexRecentEventObserver.HashBytes(currentAnchor), TailLength = tailLength, TailDigest = tailDigest,
                        FromFileLength = -1, DeltaDigest = "" };
                }
                // A long backward proof can take longer than it takes the
                // agent to append two MiB. Reconcile complete records in
                // bounded slices instead of restarting the proof forever.
                // Never publish while an unread suffix could contain a new
                // turn or a terminal event.
                long available = before.Length - cursor.End;
                int countToRead = (int)Math.Min(available, (long)MaximumLine + 1);
                byte[] chunk = new byte[countToRead];
                file.Seek(cursor.End, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, chunk);
                int completeCount = chunk.Length;
                if (completeCount > 0 && chunk[completeCount - 1] != 10)
                {
                    while (completeCount > 0 && chunk[completeCount - 1] != 10) completeCount--;
                    if (completeCount == 0)
                    {
                        if (chunk.Length > MaximumLine) throw new FormatException();
                        cursor.CatchingUp = false;
                        return null;
                    }
                }
                byte[] appended = new byte[completeCount];
                Buffer.BlockCopy(chunk, 0, appended, 0, completeCount);
                long reconciledEnd = cursor.End + completeCount;
                string lifecycle = cursor.Lifecycle, turn = cursor.Turn; long started = cursor.StartedTicks;
                ScanForward(appended, entry.Id, ref lifecycle, ref turn, ref started);
                byte[] checkAppended = new byte[completeCount]; file.Seek(cursor.End, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, checkAppended);
                if (!CodexRecentEventObserver.Same(appended, checkAppended)) { cursor = null; return null; }
                int newBlocks = (completeCount + BlockBytes - 1) / BlockBytes;
                if (newBlocks > MaximumProofBlocks - cursor.AppendedBlocks.Count) { cursor = null; return null; }
                for (int offset = 0; offset < completeCount; offset += BlockBytes)
                {
                    int blockCount = Math.Min(BlockBytes, completeCount - offset);
                    cursor.AppendedBlocks.Add(new ProofBlock { Offset = cursor.End + offset, Count = blockCount,
                        Digest = CodexRecentEventObserver.HashBytes(appended, offset, blockCount) });
                }
                byte[] reconciledAnchor = CodexRecentEventObserver.ReadAnchor(file, reconciledEnd);
                CodexRecentEventObserver.FileIdentity reconciled = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                    !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.End)) ||
                    !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)) ||
                    !CodexRecentEventObserver.Same(reconciledAnchor, CodexRecentEventObserver.ReadAnchor(file, reconciledEnd)))
                { cursor = null; return null; }
                cursor.Lifecycle = lifecycle; cursor.Turn = turn; cursor.StartedTicks = started;
                cursor.End = reconciledEnd; cursor.LastLength = reconciled.Length; cursor.LastWrite = reconciled.WriteStamp;
                cursor.EndAnchor = reconciledAnchor;
                cursor.CatchingUp = reconciledEnd < before.Length;
                if (cursor.CatchingUp) return null;
                int recheckTailLength = (int)Math.Min((long)ProofTailBytes, cursor.End);
                byte[] initialTail = new byte[recheckTailLength], initialTailCheck = new byte[recheckTailLength];
                try
                {
                    file.Seek(cursor.End - recheckTailLength, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, initialTail);
                    file.Seek(cursor.End - recheckTailLength, SeekOrigin.Begin); CodexRecentEventObserver.ReadExactly(file, initialTailCheck);
                    if (!CodexRecentEventObserver.Same(initialTail, initialTailCheck)) { cursor = null; return null; }
                    cursor.RecheckTailDigest = CodexRecentEventObserver.HashBytes(initialTail);
                }
                finally { Array.Clear(initialTail, 0, initialTail.Length); Array.Clear(initialTailCheck, 0, initialTailCheck.Length); }
                CodexRecentEventObserver.FileIdentity tailCheck = CodexRecentEventObserver.VerifyStillSelected(handle, entry.Path, before);
                if (!CodexRecentEventObserver.Same(cursor.Header, CodexRecentEventObserver.ReadHeader(file, entry.Id)) ||
                    !CodexRecentEventObserver.Same(cursor.EndAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.End)) ||
                    !CodexRecentEventObserver.Same(cursor.PositionAnchor, CodexRecentEventObserver.ReadAnchor(file, cursor.Position)))
                { cursor = null; return null; }
                cursor.LastLength = tailCheck.Length; cursor.LastWrite = tailCheck.WriteStamp;
                cursor.Rechecking = true; cursor.CatchingUp = true;
                cursor.RecheckCutoff = cursor.End; cursor.RecheckWrite = before.WriteStamp;
                cursor.RecheckPosition = cursor.InitialEnd; cursor.RecheckHash = new byte[32]; cursor.RecheckBlock = 0;
                return null;
            }
        }

        private static void ScanBackward(Cursor cursor, byte[] block, bool beginsFile, string id)
        {
            byte[] data = new byte[block.Length + cursor.Carry.Length];
            Buffer.BlockCopy(block, 0, data, 0, block.Length);
            Buffer.BlockCopy(cursor.Carry, 0, data, block.Length, cursor.Carry.Length);
            int end = data.Length;
            for (int i = data.Length - 1; i >= 0; i--)
            {
                if (data[i] != 10) continue;
                if (end > i + 1 && BackwardLine(cursor, data, i + 1, end - i - 1, id)) break;
                end = i;
            }
            if (!cursor.Found && beginsFile && end > 0) BackwardLine(cursor, data, 0, end, id);
            if (cursor.Found || beginsFile) { cursor.Carry = new byte[0]; if (!cursor.Found) cursor.Exhausted = true; return; }
            if (end > MaximumLine) throw new FormatException();
            cursor.Carry = new byte[end]; Buffer.BlockCopy(data, 0, cursor.Carry, 0, end);
        }

        private static bool BackwardLine(Cursor cursor, byte[] data, int start, int count, string id)
        {
            if (count > 0 && data[start + count - 1] == 13) count--;
            if (count <= 0 || count > MaximumLine) throw new FormatException();
            byte[] line = new byte[count]; Buffer.BlockCopy(data, start, line, 0, count);
            CodexRecentEventObserver.Metadata record = CodexRecentEventObserver.Metadata.Parse(line, MaximumLine);
            if (record.Type != "event_msg") return false;
            if (record.PayloadType == "thread_rolled_back") throw new FormatException();
            if ((record.PayloadType == "task_started" || record.PayloadType == "turn_started" ||
                 record.PayloadType == "task_complete" || record.PayloadType == "turn_complete" || record.PayloadType == "turn_aborted") &&
                !String.IsNullOrEmpty(record.ThreadId) && !String.Equals(record.ThreadId, id, StringComparison.Ordinal)) throw new FormatException();
            if (record.PayloadType == "task_started" || record.PayloadType == "turn_started")
            {
                if (!CodexRecentEventObserver.ValidTurn(record.TurnId)) throw new FormatException();
                string terminal;
                cursor.Turn = record.TurnId;
                cursor.Lifecycle = cursor.Terminals.TryGetValue(record.TurnId, out terminal) ? terminal : "task_started";
                cursor.StartedTicks = ParseTimestamp(record.Timestamp);
                cursor.Found = true;
                return true;
            }
            if (record.PayloadType == "task_complete" || record.PayloadType == "turn_complete" || record.PayloadType == "turn_aborted")
            {
                if (!CodexRecentEventObserver.ValidTurn(record.TurnId) || cursor.Terminals.Count >= 1024) throw new FormatException();
                if (!cursor.Terminals.ContainsKey(record.TurnId)) cursor.Terminals[record.TurnId] = record.PayloadType == "turn_aborted" ? "turn_aborted" : "task_complete";
            }
            return false;
        }

        internal static void ScanForward(byte[] data, string id, ref string lifecycle, ref string turn, ref long started)
        {
            int start = 0;
            for (int i = 0; i < data.Length; i++)
            {
                if (data[i] != 10) continue;
                int count = i - start; if (count > 0 && data[start + count - 1] == 13) count--;
                if (count <= 0 || count > MaximumLine) throw new FormatException();
                byte[] line = new byte[count]; Buffer.BlockCopy(data, start, line, 0, count); start = i + 1;
                CodexRecentEventObserver.Metadata record = CodexRecentEventObserver.Metadata.Parse(line, MaximumLine);
                if (record.Type != "event_msg") continue;
                if (record.PayloadType == "thread_rolled_back") throw new FormatException();
                if ((record.PayloadType == "task_started" || record.PayloadType == "turn_started" ||
                     record.PayloadType == "task_complete" || record.PayloadType == "turn_complete" || record.PayloadType == "turn_aborted") &&
                    !String.IsNullOrEmpty(record.ThreadId) && !String.Equals(record.ThreadId, id, StringComparison.Ordinal)) throw new FormatException();
                if (record.PayloadType == "task_started" || record.PayloadType == "turn_started")
                {
                    if (!CodexRecentEventObserver.ValidTurn(record.TurnId)) throw new FormatException();
                    turn = record.TurnId; lifecycle = "task_started"; started = ParseTimestamp(record.Timestamp);
                }
                else if (record.PayloadType == "task_complete" || record.PayloadType == "turn_complete" || record.PayloadType == "turn_aborted")
                {
                    if (!CodexRecentEventObserver.ValidTurn(record.TurnId)) throw new FormatException();
                    if (String.Equals(record.TurnId, turn, StringComparison.Ordinal)) lifecycle = record.PayloadType == "turn_aborted" ? "turn_aborted" : "task_complete";
                }
            }
            if (start != data.Length) throw new FormatException();
        }

        private static long ParseTimestamp(string value)
        {
            DateTimeOffset timestamp;
            return DateTimeOffset.TryParse(value, System.Globalization.CultureInfo.InvariantCulture,
                System.Globalization.DateTimeStyles.RoundtripKind, out timestamp) ? timestamp.UtcDateTime.Ticks : DateTime.MinValue.Ticks;
        }

        private static byte[] FoldHash(byte[] prior, byte[] block)
        {
            byte[] combined = new byte[prior.Length + block.Length];
            Buffer.BlockCopy(prior, 0, combined, 0, prior.Length);
            Buffer.BlockCopy(block, 0, combined, prior.Length, block.Length);
            using (var hash = System.Security.Cryptography.SHA256.Create()) return hash.ComputeHash(combined);
        }

        public void Dispose() { lock (gate) { disposed = true; entries.Clear(); } stopped.Set(); }
    }

    public sealed class RootEvidenceSnapshot
    {
        public bool Complete { get; internal set; }
        public bool RootsAgree { get; internal set; }
        public int VersionCount { get; internal set; }
        public long CheckCount { get; internal set; }
    }

    // A complete, read-only scan is required before a parent is considered a
    // root. All directory and header reads stay on one bounded background task.
    public sealed class CodexRootEvidenceReader : IDisposable
    {
        private const int MaximumRequests = 256;
        private const int MaximumEntries = 100000;
        private const int MaximumVersions = 64;
        private const int MaximumSeconds = 60;
        private const int RetrySeconds = 5;
        private const int FreshSeconds = 15;
        private readonly object gate = new object();
        private readonly string home, root;
        private readonly WaitHandle fixtureGate;
        private readonly Dictionary<string, RootEntry> entries = new Dictionary<string, RootEntry>(StringComparer.OrdinalIgnoreCase);
        private Task<RootResult> pending;
        private FileSystemWatcher watcher;
        private string pendingId;
        private long pendingGeneration, generation;
        private bool watcherFailed;
        private volatile bool disposed;

        private sealed class RootEntry
        {
            public string Path, Identity;
            public long Generation, Requested, Attempted, Checked, Checks;
            public RootResult Result;
        }
        private sealed class RootResult
        {
            public bool Complete, RootsAgree;
            public int Count;
        }
        private sealed class Version
        {
            public string Path, Identity;
        }

        public CodexRootEvidenceReader(string codexHome) : this(codexHome, null) { }

        // A gate is used only by isolated tests of nonblocking requests.
        public CodexRootEvidenceReader(string codexHome, WaitHandle fixtureGate)
        {
            home = Path.GetFullPath(codexHome);
            root = Path.GetFullPath(Path.Combine(home, "sessions")).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            this.fixtureGate = fixtureGate;
        }

        public RootEvidenceSnapshot Snapshot(string threadId, string selectedPath, string selectedIdentity)
        {
            Guid parsed;
            if (!Guid.TryParseExact(threadId, "D", out parsed) || String.IsNullOrEmpty(selectedPath) ||
                String.IsNullOrEmpty(selectedIdentity)) return new RootEvidenceSnapshot();
            string path;
            try
            {
                path = Path.GetFullPath(selectedPath);
                if (!path.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) return new RootEvidenceSnapshot();
            }
            catch { return new RootEvidenceSnapshot(); }
            lock (gate)
            {
                if (disposed) return new RootEvidenceSnapshot();
                long now = Stopwatch.GetTimestamp();
                RootEntry entry;
                if (!entries.TryGetValue(threadId, out entry) || !String.Equals(entry.Path, path, StringComparison.OrdinalIgnoreCase) ||
                    !String.Equals(entry.Identity, selectedIdentity, StringComparison.Ordinal))
                {
                    if (!entries.ContainsKey(threadId) && entries.Count >= MaximumRequests) EvictOldest();
                    entry = new RootEntry { Path = path, Identity = selectedIdentity, Generation = ++generation };
                    entries[threadId] = entry;
                }
                entry.Requested = now;
                if (pending != null && pending.IsCompleted)
                {
                    try
                    {
                        RootEntry current;
                        RootResult result = pending.Result;
                        if (entries.TryGetValue(pendingId, out current) && current.Generation == pendingGeneration)
                        {
                            current.Result = result;
                            current.Checked = Stopwatch.GetTimestamp();
                            current.Checks++;
                        }
                    }
                    catch { }
                    pending = null;
                }
                if (pending == null)
                {
                    string nextId = null; RootEntry next = null;
                    foreach (KeyValuePair<string, RootEntry> item in entries)
                    {
                        if (now - item.Value.Requested > FreshSeconds * Stopwatch.Frequency ||
                            (item.Value.Attempted != 0 && now - item.Value.Attempted < RetrySeconds * Stopwatch.Frequency)) continue;
                        if (next == null || item.Value.Attempted < next.Attempted) { nextId = item.Key; next = item.Value; }
                    }
                    if (next != null)
                    {
                        next.Attempted = now; pendingId = nextId; pendingGeneration = next.Generation;
                        string chosenId = nextId, chosenPath = next.Path, chosenIdentity = next.Identity;
                        pending = Task.Factory.StartNew(() => Scan(chosenId, chosenPath, chosenIdentity), CancellationToken.None,
                                                        TaskCreationOptions.None, TaskScheduler.Default);
                    }
                }
                bool fresh = watcher != null && !watcherFailed && entry.Result != null && entry.Result.Complete && entry.Checked != 0 &&
                             now - entry.Checked <= FreshSeconds * Stopwatch.Frequency;
                return new RootEvidenceSnapshot { Complete = fresh, RootsAgree = fresh && entry.Result.RootsAgree,
                                                  VersionCount = fresh ? entry.Result.Count : 0, CheckCount = entry.Checks };
            }
        }

        private void EvictOldest()
        {
            string oldest = null; long when = Int64.MaxValue;
            foreach (KeyValuePair<string, RootEntry> item in entries)
                if (item.Value.Requested < when) { oldest = item.Key; when = item.Value.Requested; }
            if (oldest != null) entries.Remove(oldest);
        }

        private RootResult Scan(string id, string selectedPath, string selectedIdentity)
        {
            RootResult incomplete = new RootResult();
            try
            {
                if (fixtureGate != null) fixtureGate.WaitOne();
                if (disposed || !EnsureWatcher()) return incomplete;
                Type reader = null;
                foreach (System.Reflection.Assembly assembly in AppDomain.CurrentDomain.GetAssemblies())
                {
                    reader = assembly.GetType("AITaskMonitor.CodexTitles.RolloutReader", false);
                    if (reader != null) break;
                }
                var validate = reader == null ? null : reader.GetMethod("ValidatePath", System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Static);
                if (validate == null) return incomplete;
                Stack<string> directories = new Stack<string>(); directories.Push(root);
                List<Version> versions = new List<Version>();
                Stopwatch clock = Stopwatch.StartNew(); int visited = 0; bool selectedFound = false;
                while (directories.Count != 0)
                {
                    if (disposed || clock.Elapsed.TotalSeconds > MaximumSeconds) return incomplete;
                    string directory = directories.Pop();
                    FileAttributes directoryAttributes = File.GetAttributes(directory);
                    if ((directoryAttributes & FileAttributes.Directory) == 0 || (directoryAttributes & FileAttributes.ReparsePoint) != 0) return incomplete;
                    foreach (string item in Directory.EnumerateFileSystemEntries(directory))
                    {
                        if (disposed || ++visited > MaximumEntries || clock.Elapsed.TotalSeconds > MaximumSeconds) return incomplete;
                        FileAttributes attributes = File.GetAttributes(item);
                        if ((attributes & FileAttributes.ReparsePoint) != 0)
                        {
                            if ((attributes & FileAttributes.Directory) != 0 || MatchesThreadFile(Path.GetFileName(item), id)) return incomplete;
                            continue;
                        }
                        if ((attributes & FileAttributes.Directory) != 0) { directories.Push(item); continue; }
                        if (!MatchesThreadFile(Path.GetFileName(item), id)) continue;
                        // Compressed rollouts are not decoded here. Their mere
                        // presence makes the set of root headers incomplete.
                        if (item.EndsWith(".jsonl.zst", StringComparison.OrdinalIgnoreCase)) return incomplete;
                        if (versions.Count >= MaximumVersions) return incomplete;
                        object[] args = new object[] { home, id, item, null };
                        if (!(bool)validate.Invoke(null, args) || args[3] == null) return incomplete;
                        object reference = args[3]; Type type = reference.GetType();
                        bool conflict = (bool)type.GetField("Conflict").GetValue(reference);
                        bool isRoot = (bool)type.GetField("IsRoot").GetValue(reference);
                        string identity = (string)type.GetField("IdentityToken").GetValue(reference);
                        if (conflict || !isRoot || String.IsNullOrEmpty(identity))
                            return new RootResult { Complete = true, RootsAgree = false, Count = versions.Count + 1 };
                        if (String.Equals(Path.GetFullPath(item), selectedPath, StringComparison.OrdinalIgnoreCase))
                        {
                            selectedFound = String.Equals(identity, selectedIdentity, StringComparison.Ordinal);
                            if (!selectedFound) return incomplete;
                        }
                        versions.Add(new Version { Path = item, Identity = identity });
                    }
                }
                if (!selectedFound || versions.Count == 0) return incomplete;
                foreach (Version version in versions)
                    if (!String.Equals(CodexRecentEventObserver.CaptureHeaderIdentity(version.Path, id), version.Identity, StringComparison.Ordinal))
                        return incomplete;
                return new RootResult { Complete = true, RootsAgree = true, Count = versions.Count };
            }
            catch { return incomplete; }
        }

        private static bool MatchesThreadFile(string name, string id)
        {
            if (name.EndsWith(".jsonl.zst", StringComparison.OrdinalIgnoreCase)) name = name.Substring(0, name.Length - 4);
            if (!name.StartsWith("rollout-", StringComparison.OrdinalIgnoreCase)) return false;
            string prefix = "-" + id; int at = name.LastIndexOf(prefix, StringComparison.OrdinalIgnoreCase);
            if (at < 0) return false;
            string suffix = name.Substring(at + prefix.Length); Guid parsed;
            return String.Equals(suffix, ".jsonl", StringComparison.OrdinalIgnoreCase) ||
                   (suffix.Length == 43 && suffix[0] == '_' && suffix.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase) &&
                    Guid.TryParseExact(suffix.Substring(1, 36), "D", out parsed));
        }

        private bool EnsureWatcher()
        {
            FileSystemWatcher old;
            lock (gate)
            {
                if (disposed) return false;
                if (watcher != null && !watcherFailed) return true;
                old = watcher; watcher = null;
            }
            if (old != null) old.Dispose();
            FileSystemWatcher created = null;
            try
            {
                created = new FileSystemWatcher(root, "*");
                created.IncludeSubdirectories = true;
                created.NotifyFilter = NotifyFilters.FileName | NotifyFilters.DirectoryName | NotifyFilters.LastWrite;
                created.Created += OnChange; created.Deleted += OnChange; created.Changed += OnChange;
                created.Renamed += OnRename; created.Error += OnWatcherError;
                created.EnableRaisingEvents = true;
                lock (gate)
                {
                    if (disposed) { created.Dispose(); return false; }
                    watcher = created; watcherFailed = false;
                }
                return true;
            }
            catch { if (created != null) created.Dispose(); return false; }
        }

        private void OnChange(object sender, FileSystemEventArgs change)
        {
            InvalidateChangedPath(change.FullPath, change.ChangeType == WatcherChangeTypes.Changed);
        }

        private void OnRename(object sender, RenamedEventArgs change)
        {
            InvalidateChangedPath(change.OldFullPath, false);
            InvalidateChangedPath(change.FullPath, false);
        }

        private void InvalidateChangedPath(string path, bool contentOnly)
        {
            string name = Path.GetFileName(path);
            bool journal = name.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase) ||
                           name.EndsWith(".jsonl.zst", StringComparison.OrdinalIgnoreCase);
            if (!journal && contentOnly) return;
            lock (gate)
            {
                if (disposed) return;
                foreach (KeyValuePair<string, RootEntry> item in entries)
                {
                    if (journal && !MatchesThreadFile(name, item.Key)) continue;
                    if (contentOnly && String.Equals(item.Value.Path, path, StringComparison.OrdinalIgnoreCase)) continue;
                    item.Value.Result = null; item.Value.Attempted = 0; item.Value.Generation = ++generation;
                }
            }
        }

        private void OnWatcherError(object sender, ErrorEventArgs error)
        {
            lock (gate)
            {
                if (disposed) return;
                watcherFailed = true;
                foreach (RootEntry entry in entries.Values)
                {
                    entry.Result = null; entry.Attempted = 0; entry.Generation = ++generation;
                }
            }
        }

        public void Dispose()
        {
            FileSystemWatcher old;
            disposed = true;
            lock (gate) { entries.Clear(); old = watcher; watcher = null; }
            if (old != null) old.Dispose();
        }
    }
}
