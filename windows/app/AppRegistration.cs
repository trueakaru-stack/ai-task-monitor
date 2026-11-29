using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Threading;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace AITaskMonitor.Registration
{
    // The interface also permits exercising the ownership policy without
    // writing to a user's registry.
    public interface IRegistrationEntry : IDisposable
    {
        bool Created { get; }
        string[] ValueNames();
        string[] SubKeyNames();
        object Read(string name);
        void WriteString(string name, string value);
        void WriteNumber(string name, int value);
        void Commit();
        void Delete();
    }

    public interface IRegistrationStore
    {
        IRegistrationEntry OpenExisting();
        IRegistrationEntry OpenOrCreate();
    }

    public sealed class WindowsRegistrationStore : IRegistrationStore
    {
        const string ParentPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall";
        const string ProductKey = "AI-Task-Monitor-{BA2D88F2-CAEA-4F2E-B634-7B22F50D02CD}";
        const int KeyReadWrite = 0x2001f;
        readonly string parentPath;
        readonly string productKey;

        public WindowsRegistrationStore() : this(ParentPath, ProductKey) { }
        internal WindowsRegistrationStore(string parentPath, string productKey)
        { this.parentPath = parentPath; this.productKey = productKey; }

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegCreateKeyTransacted(SafeRegistryHandle parent, string subkey, int reserved,
            string className, int options, int desiredAccess, IntPtr securityAttributes,
            out SafeRegistryHandle result, out int disposition, SafeFileHandle transaction, IntPtr extendedParameter);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegOpenKeyTransacted(SafeRegistryHandle parent, string subkey, int options,
            int desiredAccess, out SafeRegistryHandle result, SafeFileHandle transaction, IntPtr extendedParameter);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegDeleteKeyTransacted(SafeRegistryHandle parent, string subkey, int view,
            int reserved, SafeFileHandle transaction, IntPtr extendedParameter);
        [DllImport("ktmw32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern SafeFileHandle CreateTransaction(IntPtr attributes, IntPtr uow, int options,
            int isolationLevel, int isolationFlags, int timeout, string description);
        [DllImport("ktmw32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        static extern bool CommitTransaction(SafeFileHandle transaction);

        IRegistrationEntry Open(bool create)
        {
            RegistryKey parent = Registry.CurrentUser.OpenSubKey(parentPath, true);
            if (parent == null)
            {
                if (!create) return null;
                // A new Windows user profile may not have the per-user
                // Uninstall key yet. Creating its standard container does
                // not alter other application entries.
                parent = Registry.CurrentUser.CreateSubKey(parentPath, true);
                if (parent == null) throw new IOException("The Windows application list is unavailable.");
            }
            SafeFileHandle transaction = null;
            SafeRegistryHandle handle = null;
            try
            {
                transaction = CreateTransaction(IntPtr.Zero, IntPtr.Zero, 0, 0, 0, 0, null);
                if (transaction.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error(), "Cannot start the application registration transaction.");
                int disposition = 2;
                int result = create ?
                    RegCreateKeyTransacted(parent.Handle, productKey, 0, null, 0, KeyReadWrite,
                        IntPtr.Zero, out handle, out disposition, transaction, IntPtr.Zero) :
                    RegOpenKeyTransacted(parent.Handle, productKey, 0, KeyReadWrite, out handle, transaction, IntPtr.Zero);
                if (!create && (result == 2 || result == 3)) return null;
                if (result != 0) throw new Win32Exception(result, "Cannot open the application registration.");
                if (disposition != 1 && disposition != 2) throw new IOException("Invalid registration disposition.");
                RegistryKey key = RegistryKey.FromHandle(handle);
                handle = null;
                WindowsEntry entry;
                try { entry = new WindowsEntry(parent, key, transaction, productKey, disposition == 1); }
                catch { key.Dispose(); throw; }
                parent = null; transaction = null;
                return entry;
            }
            finally
            {
                if (handle != null) handle.Dispose();
                if (transaction != null) transaction.Dispose();
                if (parent != null) parent.Dispose();
            }
        }

        public IRegistrationEntry OpenExisting() { return Open(false); }
        public IRegistrationEntry OpenOrCreate() { return Open(true); }

        sealed class WindowsEntry : IRegistrationEntry
        {
            readonly RegistryKey parent;
            readonly SafeFileHandle transaction;
            readonly string productKey;
            readonly string reservationName;
            RegistryKey key;
            readonly bool created;
            bool committed;

            internal WindowsEntry(RegistryKey parent, RegistryKey key, SafeFileHandle transaction, string productKey, bool created)
            {
                this.parent = parent; this.key = key; this.transaction = transaction; this.productKey = productKey; this.created = created;
                // A transactional open/read alone does not protect a key from
                // a concurrent, non-transacted writer. Make a real write
                // before reading ownership, and keep it private until the
                // transaction is committed or rolled back.
                string candidate;
                do { candidate = "AITaskMonitorTransaction-" + Guid.NewGuid().ToString("N"); }
                while (Array.Exists(key.GetValueNames(), name => String.Equals(name, candidate, StringComparison.OrdinalIgnoreCase)));
                key.SetValue(candidate, "reservation", RegistryValueKind.String);
                reservationName = candidate;
            }

            public bool Created { get { return created; } }
            public string[] ValueNames() { return Array.FindAll(key.GetValueNames(), name => !String.Equals(name, reservationName, StringComparison.OrdinalIgnoreCase)); }
            public string[] SubKeyNames() { return key.GetSubKeyNames(); }
            public object Read(string name) { return key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames); }
            public void WriteString(string name, string value) { key.SetValue(name, value, RegistryValueKind.String); }
            public void WriteNumber(string name, int value) { key.SetValue(name, value, RegistryValueKind.DWord); }
            public void Commit()
            {
                if (committed) throw new IOException("The application registration transaction has already finished.");
                if (key != null) key.DeleteValue(reservationName, true);
                if (!CommitTransaction(transaction)) throw new Win32Exception(Marshal.GetLastWin32Error(), "The application registration transaction failed.");
                committed = true;
            }
            public void Delete()
            {
                // The reservation is made before ownership is read. Commit
                // remains contingent on the transaction accepting the delete.
                int result = RegDeleteKeyTransacted(parent.Handle, productKey, 0, 0, transaction, IntPtr.Zero);
                if (result != 0) throw new Win32Exception(result, "Cannot remove the application registration.");
                key.Dispose(); key = null;
                Commit();
            }
            public void Dispose() { if (key != null) key.Dispose(); transaction.Dispose(); parent.Dispose(); }
        }
    }

    public sealed class OwnedShortcutInfo
    {
        public string Name { get; private set; }
        public string Digest { get; private set; }
        public string Identity { get; private set; }
        internal OwnedShortcutInfo(string name, string digest, string identity) { Name = name; Digest = digest; Identity = identity; }
    }

    public static class AppRegistration
    {
        const string OwnerName = "AITaskMonitorOwner";
        const string OwnerValue = "AI Task Monitor / BA2D88F2-CAEA-4F2E-B634-7B22F50D02CD / 1";
        static readonly HashSet<string> Allowed = new HashSet<string>(new[] {
            OwnerName, "InstallLocation", "DisplayName", "DisplayVersion", "DisplayIcon",
            "UninstallString", "NoModify", "NoRepair", "ShortcutName", "ShortcutSHA256", "ShortcutIdentity"
        }, StringComparer.OrdinalIgnoreCase);

        static OwnedShortcutInfo Shortcut(string name, string digest, string identity)
        {
            if (name == null && digest == null && identity == null) return null;
            if ((!String.Equals(name, "AI task monitor.lnk", StringComparison.OrdinalIgnoreCase) &&
                 !String.Equals(name, "AI task monitor (new).lnk", StringComparison.OrdinalIgnoreCase)) ||
                digest == null || digest.Length != 64 || identity == null || identity.Length != 42 ||
                identity[8] != ':' || identity[25] != ':')
                throw new IOException("The owned shortcut record is invalid.");
            foreach (char character in digest)
                if (!Uri.IsHexDigit(character)) throw new IOException("The owned shortcut digest is invalid.");
            for (int index = 0; index < identity.Length; index++)
                if (index != 8 && index != 25 && !Uri.IsHexDigit(identity[index]))
                    throw new IOException("The owned shortcut identity is invalid.");
            return new OwnedShortcutInfo(name, digest.ToUpperInvariant(), identity.ToUpperInvariant());
        }

        static OwnedShortcutInfo ReadShortcut(IRegistrationEntry entry)
        {
            object name = entry.Read("ShortcutName"), digest = entry.Read("ShortcutSHA256"), identity = entry.Read("ShortcutIdentity");
            if ((name != null && !(name is string)) || (digest != null && !(digest is string)) || (identity != null && !(identity is string)))
                throw new IOException("The owned shortcut record has an unexpected value type.");
            return Shortcut(name as string, digest as string, identity as string);
        }

        // All of this user's installer and removal processes share one lease,
        // including processes in different Windows sessions.
        public static IDisposable AcquireOperation()
        {
            string sid;
            using (WindowsIdentity identity = WindowsIdentity.GetCurrent())
            {
                if (identity == null || identity.User == null) throw new IOException("The current user cannot be verified.");
                sid = identity.User.Value;
            }
            Mutex mutex = new Mutex(false, @"Global\AI-Task-Monitor-Operation-BA2D88F2-" + sid);
            try
            {
                bool acquired;
                try { acquired = mutex.WaitOne(0); }
                catch (AbandonedMutexException) { acquired = true; }
                if (!acquired) throw new IOException("Another installation or removal is already in progress.");
                return new OperationLease(mutex);
            }
            catch { mutex.Dispose(); throw; }
        }

        sealed class OperationLease : IDisposable
        {
            Mutex mutex;
            internal OperationLease(Mutex mutex) { this.mutex = mutex; }
            public void Dispose()
            {
                if (mutex == null) return;
                try { mutex.ReleaseMutex(); } finally { mutex.Dispose(); mutex = null; }
            }
        }

        static string Normalize(string path)
        {
            if (String.IsNullOrWhiteSpace(path) || !Path.IsPathRooted(path)) throw new IOException("An absolute application path is required.");
            string full = Path.GetFullPath(path);
            if (full.IndexOf('"') >= 0 || full.IndexOf('\r') >= 0 || full.IndexOf('\n') >= 0) throw new IOException("Invalid application path.");
            return full.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        }

        static void RequireOwned(IRegistrationEntry entry, string installation, bool allowIncomplete)
        {
            if (entry.SubKeyNames().Length != 0) throw new IOException("The application registration contains unrecognized keys.");
            string[] names = entry.ValueNames();
            foreach (string name in names)
                if (!Allowed.Contains(name)) throw new IOException("The application registration contains unrecognized values.");
            if (!String.Equals(entry.Read(OwnerName) as string, OwnerValue, StringComparison.Ordinal))
                throw new IOException("The existing application registration is not owned by AI Task Monitor.");
            object location = entry.Read("InstallLocation");
            if (location == null && allowIncomplete && names.Length == 1) return;
            string registered = location as string;
            if (registered == null || !String.Equals(Normalize(registered), installation, StringComparison.OrdinalIgnoreCase))
                throw new IOException("The application registration belongs to a different installation.");
            foreach (string name in names)
            {
                object value = entry.Read(name);
                if ((String.Equals(name, "NoModify", StringComparison.OrdinalIgnoreCase) ||
                     String.Equals(name, "NoRepair", StringComparison.OrdinalIgnoreCase)) ? !(value is int) : !(value is string))
                    throw new IOException("The application registration has an unexpected value type.");
            }
            ReadShortcut(entry);
        }

        public static void Register(IRegistrationStore store, string installationPath, string systemPath, string version)
        { Register(store, installationPath, systemPath, version, null, null, null); }

        public static void Register(IRegistrationStore store, string installationPath, string systemPath, string version,
            string shortcutName, string shortcutDigest, string shortcutIdentity)
        {
            if (store == null) throw new ArgumentNullException("store");
            string installation = Normalize(installationPath);
            string system = Normalize(systemPath);
            if (String.IsNullOrWhiteSpace(version) || version.IndexOf('\r') >= 0 || version.IndexOf('\n') >= 0)
                throw new IOException("The application version is unavailable.");
            string executable = Path.Combine(installation, "AI task monitor.exe");
            string script = Path.Combine(installation, "Uninstall-CodexProgress.ps1");
            string powershell = Path.Combine(system, @"WindowsPowerShell\v1.0\powershell.exe");
            OwnedShortcutInfo newShortcut = Shortcut(shortcutName, shortcutDigest, shortcutIdentity);
            using (IRegistrationEntry entry = store.OpenOrCreate())
            {
                if (entry == null) throw new IOException("The application registration is unavailable.");
                if (entry.Created)
                {
                    if (entry.ValueNames().Length != 0 || entry.SubKeyNames().Length != 0)
                        throw new IOException("The new application registration was unexpectedly changed.");
                    entry.WriteString(OwnerName, OwnerValue);
                }
                else RequireOwned(entry, installation, true);
                entry.WriteString("InstallLocation", installation);
                entry.WriteString("DisplayName", "AI task monitor");
                entry.WriteString("DisplayVersion", version);
                entry.WriteString("DisplayIcon", "\"" + executable + "\",0");
                entry.WriteString("UninstallString", "\"" + powershell + "\" -NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"");
                entry.WriteNumber("NoModify", 1);
                entry.WriteNumber("NoRepair", 1);
                if (newShortcut != null)
                {
                    entry.WriteString("ShortcutName", newShortcut.Name);
                    entry.WriteString("ShortcutSHA256", newShortcut.Digest);
                    entry.WriteString("ShortcutIdentity", newShortcut.Identity);
                }
                RequireOwned(entry, installation, false);
                if (!String.Equals(entry.Read("DisplayName") as string, "AI task monitor", StringComparison.Ordinal) ||
                    !String.Equals(entry.Read("DisplayVersion") as string, version, StringComparison.Ordinal) ||
                    !String.Equals(entry.Read("DisplayIcon") as string, "\"" + executable + "\",0", StringComparison.Ordinal) ||
                    !(entry.Read("NoModify") is int) || (int)entry.Read("NoModify") != 1 ||
                    !(entry.Read("NoRepair") is int) || (int)entry.Read("NoRepair") != 1 ||
                    !String.Equals(entry.Read("UninstallString") as string,
                        "\"" + powershell + "\" -NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"", StringComparison.Ordinal))
                    throw new IOException("The application registration could not be verified.");
                if (newShortcut != null)
                {
                    OwnedShortcutInfo actual = ReadShortcut(entry);
                    if (actual == null || !String.Equals(actual.Name, newShortcut.Name, StringComparison.OrdinalIgnoreCase) ||
                        !String.Equals(actual.Digest, newShortcut.Digest, StringComparison.Ordinal) ||
                        !String.Equals(actual.Identity, newShortcut.Identity, StringComparison.Ordinal))
                        throw new IOException("The owned shortcut record could not be verified.");
                }
                entry.Commit();
            }
        }

        public static void CheckRemoval(IRegistrationStore store, string installationPath)
        {
            if (store == null) throw new ArgumentNullException("store");
            string installation = Normalize(installationPath);
            using (IRegistrationEntry entry = store.OpenExisting())
                if (entry != null) RequireOwned(entry, installation, true);
        }

        public static OwnedShortcutInfo GetOwnedShortcut(IRegistrationStore store, string installationPath)
        {
            if (store == null) throw new ArgumentNullException("store");
            string installation = Normalize(installationPath);
            using (IRegistrationEntry entry = store.OpenExisting())
            {
                if (entry == null) return null;
                RequireOwned(entry, installation, true);
                return ReadShortcut(entry);
            }
        }

        public static void Remove(IRegistrationStore store, string installationPath)
        {
            if (store == null) throw new ArgumentNullException("store");
            string installation = Normalize(installationPath);
            using (IRegistrationEntry entry = store.OpenExisting())
            {
                if (entry == null) return;
                RequireOwned(entry, installation, true);
                entry.Delete();
            }
        }
    }
}
