using System;
using System.Collections.Generic;
using System.Threading;

namespace AITaskMonitor.Snapshots
{
    // The owner of the mailbox is the only thread allowed to collect sources
    // or mutate source controllers. The UI only exchanges immutable strings.
    public sealed class SnapshotRequest
    {
        public string Kind { get; internal set; }
        public string Name { get; internal set; }
        public string Argument { get; internal set; }
        public string Value { get; internal set; }
        public long Generation { get; internal set; }
        public long SelectionRevision { get; internal set; }
    }

    public sealed class SnapshotResult
    {
        public string Payload { get; internal set; }
        public long Generation { get; internal set; }
        public long SelectionRevision { get; internal set; }
    }

    // A source read can outlive the bounded UI close wait. Keep its owning
    // PowerShell and runspace alive until the invocation is actually complete,
    // then dispose both without making the UI wait for a blocked source.
    public static class DeferredWorkerCleanup
    {
        private sealed class PendingCleanup
        {
            internal IDisposable Worker, Runspace;
            internal IAsyncResult Handle;
            internal System.Reflection.MethodInfo EndInvoke;
            internal RegisteredWaitHandle Registration;
        }

        private static readonly object cleanupGate = new object();
        private static readonly HashSet<PendingCleanup> pending = new HashSet<PendingCleanup>();

        public static void ReleaseWhenCompleted(IDisposable worker, IDisposable runspace, IAsyncResult handle)
        {
            if (worker == null || runspace == null || handle == null) throw new ArgumentNullException("worker, runspace or handle");
            var endInvoke = worker.GetType().GetMethod("EndInvoke", new Type[] { typeof(IAsyncResult) });
            if (endInvoke == null) throw new ArgumentException("The source worker cannot finish its invocation.");
            var cleanup = new PendingCleanup { Worker = worker, Runspace = runspace, Handle = handle, EndInvoke = endInvoke };
            lock (cleanupGate) pending.Add(cleanup);
            try {
                cleanup.Registration = ThreadPool.RegisterWaitForSingleObject(handle.AsyncWaitHandle, Release, cleanup, Timeout.Infinite, true);
            } catch {
                lock (cleanupGate) pending.Remove(cleanup);
                throw;
            }
        }

        private static void Release(object state, bool timedOut)
        {
            var cleanup = (PendingCleanup)state;
            try { cleanup.EndInvoke.Invoke(cleanup.Worker, new object[] { cleanup.Handle }); } catch { }
            try { cleanup.Worker.Dispose(); } catch { }
            try { cleanup.Runspace.Dispose(); } catch { }
            lock (cleanupGate) pending.Remove(cleanup);
        }
    }

    public sealed class SnapshotMailbox
    {
        private readonly object gate = new object();
        private readonly AutoResetEvent changed = new AutoResetEvent(false);
        private readonly ManualResetEventSlim stopped = new ManualResetEventSlim(false);
        private readonly Queue<SnapshotRequest> commands = new Queue<SnapshotRequest>();
        private bool requested, active, closing;
        private long generation, requestedSelectionRevision, activeSelectionRevision;
        private SnapshotResult ready;
        private int maxConcurrent, concurrent;

        public long Generation { get { lock (gate) return generation; } }
        public int MaxConcurrent { get { lock (gate) return maxConcurrent; } }
        public bool IsClosing { get { lock (gate) return closing; } }
        public bool HasReady { get { lock (gate) return !closing && ready != null; } }

        public bool RequestRefresh() { return RequestRefresh(0); }
        public bool RequestRefresh(long selectionRevision)
        {
            lock (gate) {
                if (closing) return false;
                requested = true;
                requestedSelectionRevision = selectionRevision;
                changed.Set();
                return true;
            }
        }

        public long Enqueue(string name, string argument, string value) { return Enqueue(name, argument, value, 0); }
        public long Enqueue(string name, string argument, string value, long selectionRevision)
        {
            if (String.IsNullOrEmpty(name)) throw new ArgumentException("Command name is required.");
            lock (gate) {
                if (closing) return -1;
                if (commands.Count >= 64) throw new InvalidOperationException("Source command queue is full.");
                generation++;
                ready = null;
                commands.Enqueue(new SnapshotRequest { Kind = "command", Name = name, Argument = argument ?? "", Value = value ?? "", Generation = generation });
                requested = true;
                requestedSelectionRevision = selectionRevision;
                changed.Set();
                return generation;
            }
        }

        public SnapshotRequest Take(int timeoutMilliseconds)
        {
            for (;;) {
                lock (gate) {
                    if (closing) return new SnapshotRequest { Kind = "stop", Generation = generation };
                    if (commands.Count != 0) return commands.Dequeue();
                    if (requested && !active) {
                        requested = false;
                        active = true;
                        activeSelectionRevision = requestedSelectionRevision;
                        concurrent++;
                        maxConcurrent = Math.Max(maxConcurrent, concurrent);
                        return new SnapshotRequest { Kind = "snapshot", Generation = generation, SelectionRevision = activeSelectionRevision };
                    }
                }
                if (!changed.WaitOne(timeoutMilliseconds)) return null;
            }
        }

        public void Complete(long capturedGeneration, string payload)
        {
            lock (gate) {
                if (!active) throw new InvalidOperationException("No snapshot is active.");
                active = false;
                concurrent--;
                if (!closing && capturedGeneration == generation && payload != null)
                    ready = new SnapshotResult { Generation = capturedGeneration, SelectionRevision = activeSelectionRevision, Payload = payload };
                if (requested || commands.Count != 0 || closing) changed.Set();
            }
        }

        public SnapshotResult Consume()
        {
            lock (gate) {
                if (closing) return null;
                SnapshotResult result = ready;
                ready = null;
                return result;
            }
        }

        public void Close()
        {
            lock (gate) {
                closing = true;
                generation++;
                ready = null;
                requested = false;
                commands.Clear();
                changed.Set();
            }
        }

        public void MarkStopped() { stopped.Set(); }
        public bool WaitForStop(int timeoutMilliseconds) { return stopped.Wait(timeoutMilliseconds); }
    }
}
