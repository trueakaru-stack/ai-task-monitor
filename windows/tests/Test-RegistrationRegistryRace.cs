using System;
using System.Reflection;
using System.Threading;
using Microsoft.Win32;
using AITaskMonitor.Registration;

// This fixture must run only on a disposable GitHub-hosted runner. It writes
// solely beneath a new random key in that runner's HKCU, never an app key.
internal static class TestRegistrationRegistryRace
{
    static void Check(bool value, string message) { if (!value) throw new Exception(message); }
    static void RequireHosted()
    {
        Check(Environment.GetEnvironmentVariable("CI") == "true" &&
            Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true" &&
            Environment.GetEnvironmentVariable("RUNNER_ENVIRONMENT") == "github-hosted" &&
            Environment.GetEnvironmentVariable("RUNNER_OS") == "Windows" &&
            Environment.GetEnvironmentVariable("DOTNET_ADD_GLOBAL_TOOLS_TO_PATH") == "0",
            "Requires a disposable hosted Windows runner.");
    }
    static IRegistrationStore Store(string parentPath, string name)
    {
        ConstructorInfo constructor = typeof(WindowsRegistrationStore).GetConstructor(
            BindingFlags.Instance | BindingFlags.NonPublic, null,
            new[] { typeof(string), typeof(string) }, null);
        Check(constructor != null, "The isolated registration fixture constructor is missing.");
        return (IRegistrationStore)constructor.Invoke(new object[] { parentPath, name });
    }
    static void SetMarker(RegistryKey parent, string name, string marker)
    {
        using (RegistryKey child = parent.CreateSubKey(name)) child.SetValue("FixtureMarker", marker, RegistryValueKind.String);
    }
    static void CheckFixture(RegistryKey parent, string name, string marker)
    {
        using (RegistryKey child = parent.OpenSubKey(name, false))
        {
            if (marker == null) { Check(child == null, "A removed fixture is still present."); return; }
            Check(child != null && (string)child.GetValue("FixtureMarker") == marker &&
                child.GetValueNames().Length == 1 && child.GetSubKeyNames().Length == 0,
                "The fixture contains unexpected data or a transaction reservation leaked.");
        }
    }
    static void Apply(IRegistrationEntry entry, bool delete)
    {
        if (delete) entry.Delete();
        else { entry.WriteString("FixtureMarker", "updated"); entry.Commit(); }
    }
    static void ExerciseRace(RegistryKey parent, string parentPath, string name, bool replace, bool delete)
    {
        SetMarker(parent, name, "owned");
        IRegistrationEntry entry = Store(parentPath, name).OpenExisting();
        Check(entry != null && (string)entry.Read("FixtureMarker") == "owned", "The original fixture was not read.");
        Exception workerError = null;
        bool workerFinished = false;
        Thread worker = new Thread(() => {
            try
            {
                using (RegistryKey other = Registry.CurrentUser.OpenSubKey(parentPath, true))
                {
                    if (replace) other.DeleteSubKey(name, true);
                    SetMarker(other, name, "foreign");
                }
            }
            catch (Exception error) { workerError = error; }
            finally { workerFinished = true; }
        });
        worker.IsBackground = true;
        worker.Start();
        if (!worker.Join(10000))
        {
            // A blocked external change cannot be deleted by this operation.
            entry.Dispose();
            Check(worker.Join(10000), "The competing fixture remained blocked after releasing the transaction.");
            Check(workerFinished && workerError == null, "The competing fixture failed after releasing the transaction.");
            CheckFixture(parent, name, "foreign");
            Console.WriteLine((replace ? "Replacement" : "Modification") + ": the operating system blocked the competitor while the transaction was open.");
            return;
        }
        if (workerError != null)
        {
            CheckFixture(parent, name, "owned");
            bool applied = false;
            try { Apply(entry, delete); applied = true; } catch { } finally { entry.Dispose(); }
            CheckFixture(parent, name, applied ? (delete ? null : "updated") : "owned");
            Console.WriteLine((replace ? "Replacement" : "Modification") + ": the operating system rejected the competing operation (" + workerError.GetType().Name + ").");
            return;
        }
        bool rejected = false;
        try { Apply(entry, delete); } catch { rejected = true; } finally { entry.Dispose(); }
        Check(rejected, delete ? "The conflicting transaction committed a deletion." : "The conflicting transaction committed an update.");
        CheckFixture(parent, name, "foreign");
        Console.WriteLine((replace ? "Replacement" : "Modification") + ": conflicting " + (delete ? "deletion" : "update") + " failed and the foreign fixture was preserved.");
    }
    public static int Main()
    {
        RequireHosted();
        string leaf = "AITaskMonitorRegistrationFixture_" + Guid.NewGuid().ToString("N");
        string parentPath = @"Software\" + leaf;
        using (RegistryKey software = Registry.CurrentUser.OpenSubKey("Software", true))
        {
            Check(software != null, "The hosted fixture parent is unavailable.");
            using (RegistryKey existing = software.OpenSubKey(leaf, false)) Check(existing == null, "The hosted fixture already exists.");
            using (RegistryKey parent = software.CreateSubKey(leaf))
            {
                // A clean user profile may not yet have an Uninstall parent.
                // Exercise creation beneath this disposable fixture, and check
                // that a read-only removal check does not create it.
                string missingParent = parentPath + @"\initially-missing\Uninstall";
                IRegistrationStore missingStore = Store(missingParent, "fixture");
                using (IRegistrationEntry absent = missingStore.OpenExisting()) Check(absent == null, "A missing parent unexpectedly contained an entry.");
                using (RegistryKey absent = parent.OpenSubKey("initially-missing", false)) Check(absent == null, "A read created the missing parent.");
                parent.SetValue("UnrelatedFixture", "preserve", RegistryValueKind.String);
                AppRegistration.Register(missingStore, @"C:\CI Fixture\AITaskMonitor", @"C:\Windows\System32", "1.2.3");
                using (RegistryKey created = parent.OpenSubKey(@"initially-missing\Uninstall\fixture", false))
                    Check(created != null && (string)created.GetValue("DisplayVersion") == "1.2.3", "A missing registration parent was not created.");
                Check((string)parent.GetValue("UnrelatedFixture") == "preserve", "Creating the parent changed unrelated registry data.");
                AppRegistration.Remove(missingStore, @"C:\CI Fixture\AITaskMonitor");
                using (RegistryKey removed = parent.OpenSubKey(@"initially-missing\Uninstall\fixture", false)) Check(removed == null, "The entry under the new parent was not removed.");
                IRegistrationStore store = Store(parentPath, "normal");
                AppRegistration.Register(store, @"C:\CI Fixture\AITaskMonitor", @"C:\Windows\System32", "1.2.3");
                using (RegistryKey key = parent.OpenSubKey("normal", false))
                    Check(key != null && (string)key.GetValue("DisplayVersion") == "1.2.3" &&
                        !Array.Exists(key.GetValueNames(), value => value.StartsWith("AITaskMonitorTransaction-", StringComparison.Ordinal)),
                        "The transaction did not register the fixture or leaked a reservation.");
                AppRegistration.Remove(store, @"C:\CI Fixture\AITaskMonitor");
                using (RegistryKey key = parent.OpenSubKey("normal", false)) Check(key == null, "The owned fixture was not removed.");
                ExerciseRace(parent, parentPath, "modify", false, true);
                ExerciseRace(parent, parentPath, "replace", true, true);
                ExerciseRace(parent, parentPath, "modify_update", false, false);
                ExerciseRace(parent, parentPath, "replace_update", true, false);
            }
        }
        Console.WriteLine("Hosted registration fixture completed without touching the application's registry key.");
        return 0;
    }
}
