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
    static string ReadMarker(RegistryKey parent, string name)
    {
        using (RegistryKey child = parent.OpenSubKey(name, false)) return child == null ? null : child.GetValue("FixtureMarker") as string;
    }
    static void ExerciseRace(RegistryKey parent, string parentPath, string name, bool replace)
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
            Check(workerFinished, "The competing fixture did not finish.");
            Console.WriteLine((replace ? "Replacement" : "Modification") + ": the operating system blocked the competitor while the transaction was open.");
            return;
        }
        if (workerError != null)
        {
            entry.Dispose();
            Console.WriteLine((replace ? "Replacement" : "Modification") + ": the operating system rejected the competing operation (" + workerError.GetType().Name + ").");
            return;
        }
        bool rejected = false;
        try { entry.Delete(); } catch { rejected = true; } finally { entry.Dispose(); }
        Check(rejected, "The conflicting transaction committed a deletion.");
        Check(ReadMarker(parent, name) == "foreign", "The replacement or modified fixture was deleted or changed.");
        Console.WriteLine((replace ? "Replacement" : "Modification") + ": conflicting deletion failed and the foreign fixture was preserved.");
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
                IRegistrationStore store = Store(parentPath, "normal");
                AppRegistration.Register(store, @"C:\CI Fixture\AITaskMonitor", @"C:\Windows\System32", "1.2.3");
                using (RegistryKey key = parent.OpenSubKey("normal", false))
                    Check(key != null && (string)key.GetValue("DisplayVersion") == "1.2.3", "The transaction did not register the fixture.");
                AppRegistration.Remove(store, @"C:\CI Fixture\AITaskMonitor");
                using (RegistryKey key = parent.OpenSubKey("normal", false)) Check(key == null, "The owned fixture was not removed.");
                ExerciseRace(parent, parentPath, "modify", false);
                ExerciseRace(parent, parentPath, "replace", true);
            }
        }
        Console.WriteLine("Hosted registration fixture completed without touching the application's registry key.");
        return 0;
    }
}
