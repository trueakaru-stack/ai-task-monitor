using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using AITaskMonitor.Registration;

// Only an in-memory store is used here. The real registry is not opened.
internal sealed class MemoryRegistrationStore : IRegistrationStore
{
    internal bool Exists, HasChild, FailDelete;
    internal int WritesBeforeFailure = Int32.MaxValue;
    internal readonly Dictionary<string, object> Values = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
    public IRegistrationEntry OpenExisting() { return Exists ? new Entry(this, false) : null; }
    public IRegistrationEntry OpenOrCreate()
    {
        bool created = !Exists;
        Exists = true;
        return new Entry(this, created);
    }
    internal string Snapshot()
    {
        return Exists + "/" + HasChild + "/" + String.Join("|", Values.OrderBy(v => v.Key, StringComparer.OrdinalIgnoreCase)
            .Select(v => v.Key + "=" + Convert.ToString(v.Value)).ToArray());
    }
    sealed class Entry : IRegistrationEntry
    {
        readonly MemoryRegistrationStore store;
        readonly bool created;
        internal Entry(MemoryRegistrationStore store, bool created) { this.store = store; this.created = created; }
        public bool Created { get { return created; } }
        public string[] ValueNames() { return store.Values.Keys.ToArray(); }
        public string[] SubKeyNames() { return store.HasChild ? new[] { "foreign" } : new string[0]; }
        public object Read(string name) { object value; return store.Values.TryGetValue(name, out value) ? value : null; }
        void Write(string name, object value)
        {
            if (store.WritesBeforeFailure <= 0) throw new InvalidOperationException("Injected write failure");
            store.WritesBeforeFailure--;
            store.Values[name] = value;
        }
        public void WriteString(string name, string value) { Write(name, value); }
        public void WriteNumber(string name, int value) { Write(name, value); }
        public void Commit() { }
        public void Delete()
        {
            if (store.FailDelete) throw new InvalidOperationException("Injected deletion failure");
            store.Exists = false; store.Values.Clear();
        }
        public void Dispose() { }
    }
}

internal static class TestAppRegistration
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CommandLineToArgvW(string command, out int count);
    [DllImport("kernel32.dll")]
    static extern IntPtr LocalFree(IntPtr memory);
    static void Check(bool value, string message) { if (!value) throw new Exception(message); }
    static void Rejected(Action action)
    {
        bool rejected = false;
        try { action(); } catch (System.IO.IOException) { rejected = true; }
        Check(rejected, "A conflicting registration was accepted.");
    }
    static string[] SplitCommand(string command)
    {
        int count;
        IntPtr pointer = CommandLineToArgvW(command, out count);
        if (pointer == IntPtr.Zero) throw new Exception("Cannot parse the uninstall command.");
        try
        {
            string[] args = new string[count];
            for (int i = 0; i < count; i++) args[i] = Marshal.PtrToStringUni(Marshal.ReadIntPtr(pointer, i * IntPtr.Size));
            return args;
        }
        finally { LocalFree(pointer); }
    }
    public static int Main()
    {
        const string path = @"C:\Users\User Name & QA\AppData\Local\AITaskMonitor";
        const string system = @"C:\Windows\System32";
        MemoryRegistrationStore store = new MemoryRegistrationStore();
        AppRegistration.Register(store, path, system, "0.2.14");
        Check((string)store.Values["DisplayName"] == "AI task monitor" && (string)store.Values["DisplayVersion"] == "0.2.14", "The application identity is incorrect.");
        Check((int)store.Values["NoModify"] == 1 && (int)store.Values["NoRepair"] == 1, "Unsupported maintenance actions were enabled.");
        string[] args = SplitCommand((string)store.Values["UninstallString"]);
        Check(args.Length == 6 && args[0] == system + @"\WindowsPowerShell\v1.0\powershell.exe" &&
            args[1] == "-NoProfile" && args[2] == "-ExecutionPolicy" && args[3] == "Bypass" &&
            args[4] == "-File" && args[5] == path + @"\Uninstall-CodexProgress.ps1", "The uninstall command does not preserve the full path and arguments.");
        AppRegistration.Register(store, path, system, "0.2.15");
        Check((string)store.Values["DisplayVersion"] == "0.2.15", "An owned entry was not updated.");
        string digest = new String('A', 64);
        const string identity = "00000001:0000000200000003:0000000400000005";
        AppRegistration.Register(store, path, system, "0.2.15", "AI task monitor (new).lnk", digest, identity);
        OwnedShortcutInfo owned = AppRegistration.GetOwnedShortcut(store, path);
        Check(owned != null && owned.Name == "AI task monitor (new).lnk" && owned.Digest == digest && owned.Identity == identity,
            "The created shortcut identity was not retained.");
        AppRegistration.Register(store, path, system, "0.2.16");
        Check(AppRegistration.GetOwnedShortcut(store, path).Identity == identity, "An update lost the owned shortcut identity.");
        Rejected(() => AppRegistration.Register(store, path, system, "0.2.16", @"..\foreign.lnk", digest, identity));

        string before = store.Snapshot();
        Rejected(() => AppRegistration.Register(store, path + "-other", system, "0.2.15"));
        Rejected(() => AppRegistration.Remove(store, path + "-other"));
        Check(before == store.Snapshot(), "A different installation was modified.");
        store.Values["UnrelatedValue"] = "preserve"; before = store.Snapshot();
        Rejected(() => AppRegistration.Register(store, path, system, "0.2.15"));
        Rejected(() => AppRegistration.Remove(store, path));
        Check(before == store.Snapshot(), "An entry with an unrelated value was modified.");
        store.Values.Remove("UnrelatedValue"); store.HasChild = true; before = store.Snapshot();
        Rejected(() => AppRegistration.Remove(store, path));
        Check(before == store.Snapshot(), "A foreign subkey was modified.");
        store.HasChild = false; store.FailDelete = true; before = store.Snapshot();
        try { AppRegistration.Remove(store, path); throw new Exception("Deletion failure was ignored."); }
        catch (InvalidOperationException) { }
        Check(before == store.Snapshot(), "A failed deletion removed the entry.");
        store.FailDelete = false; AppRegistration.Remove(store, path);
        Check(!store.Exists, "The owned entry was not removed.");
        AppRegistration.Remove(store, path);

        MemoryRegistrationStore foreign = new MemoryRegistrationStore();
        foreign.Exists = true; foreign.Values["DisplayName"] = "Unrelated program"; before = foreign.Snapshot();
        Rejected(() => AppRegistration.Register(foreign, path, system, "0.2.14"));
        Rejected(() => AppRegistration.Remove(foreign, path));
        Check(before == foreign.Snapshot(), "An unrelated program entry was modified.");

        MemoryRegistrationStore retry = new MemoryRegistrationStore(); retry.WritesBeforeFailure = 1;
        try { AppRegistration.Register(retry, path, system, "0.2.14"); throw new Exception("Write failure was ignored."); }
        catch (InvalidOperationException) { }
        retry.WritesBeforeFailure = Int32.MaxValue;
        AppRegistration.Register(retry, path, system, "0.2.14");
        Check((string)retry.Values["DisplayVersion"] == "0.2.14", "A partially created entry could not be repaired.");
        MemoryRegistrationStore partial = new MemoryRegistrationStore(); partial.WritesBeforeFailure = 1;
        try { AppRegistration.Register(partial, path, system, "0.2.14"); throw new Exception("Write failure was ignored."); }
        catch (InvalidOperationException) { }
        AppRegistration.CheckRemoval(partial, path);
        AppRegistration.Remove(partial, path);
        Check(!partial.Exists, "A partially created owned entry could not be removed.");
        Console.WriteLine("In-memory registration: creation, update, paths with spaces, conflicts, failures, retry and removal passed.");
        return 0;
    }
}
