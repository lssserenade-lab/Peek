using System.Diagnostics;

namespace Peek;

// The verified new single-file app runs once as a helper while the old Peek.exe exits.
// Never accept a destination or command line from a release or from the caller.
internal static class InstallUpdate
{
    static string Self => Environment.ProcessPath!;
    public static string Current => typeof(Program).Assembly.GetName().Version!.ToString(3);
    static string EventName(string id) => @"Local\Peek.Update." + id;
    static string Folder(string parent, string id) => Path.Combine(parent, ".peek-update-" + id);
    static string Exe(string folder) => Path.Combine(folder, "Peek.exe");
    static string Info(string folder) => Path.Combine(folder, "Peek-Update.json");
    static string Backup(string folder) => Path.Combine(folder, "previous.exe");

    static Process Start(string path, params string[] args)
    {
        var info = new ProcessStartInfo(path) { UseShellExecute = false, WorkingDirectory = Path.GetDirectoryName(path)! };
        foreach (var arg in args) info.ArgumentList.Add(arg);
        return Process.Start(info) ?? throw new IOException();
    }

    public static async Task Prepare(PeekUpdate update, byte[] signed, IProgress<int> progress,
                                     Func<bool> ready, CancellationToken token)
    {
        if (Path.GetFileName(Self) != "Peek.exe")
            throw new InvalidDataException("请保留原文件名 Peek.exe，或从发布页手动更新。");
        string id = Guid.NewGuid().ToString("N");
        string folder = Folder(Path.GetDirectoryName(Self)!, id);
        Directory.CreateDirectory(folder);
        bool handedOff = false;
        try
        {
            await update.Download(Exe(folder), progress, token);
            await File.WriteAllBytesAsync(Info(folder), signed, token);
            token.ThrowIfCancellationRequested();
            if (!ready()) throw new InvalidDataException("请先完成编辑或关闭对话框，再重试更新。");
            using var signal = new EventWaitHandle(false, EventResetMode.ManualReset, EventName(id));
            using var helper = Start(Exe(folder), "--apply-update", Environment.ProcessId.ToString(), id);
            if (!await Task.Run(() => signal.WaitOne(TimeSpan.FromSeconds(30)), token))
                throw new IOException("无法启动更新程序。");
            handedOff = true;
        }
        finally
        {
            if (!handedOff) Cleanup(folder);
        }
    }

    static void Cleanup(string folder)
    {
        try
        {
            File.Delete(Exe(folder));
            File.Delete(Info(folder));
            File.Delete(Backup(folder));
            Directory.Delete(folder);
        }
        catch (Exception) { /* Another process may still be releasing a file. */ }
    }

    public static bool Handle(string[] args)
    {
        if (args.Length != 3 || !Guid.TryParseExact(args[2],"N",out _) || !int.TryParse(args[1],out int pid)) return false;
        string id = args[2];
        if (args[0] == "--updated")
        {
            var folder = Folder(Path.GetDirectoryName(Self)!,id);
            _ = Task.Run(() => {
                try
                {
                    using var helper = Process.GetProcessById(pid);
                    if (!helper.WaitForExit(15000)) return;
                }
                catch (ArgumentException) { }
                if (Directory.Exists(folder) && !File.GetAttributes(folder).HasFlag(FileAttributes.ReparsePoint))
                    Cleanup(folder);
            });
            return false;
        }
        if (args[0] != "--apply-update") return false;
        try
        {
            using var parent = Process.GetProcessById(pid);
            var installed = parent.MainModule!.FileName;
            var folder = Folder(Path.GetDirectoryName(installed)!,id);
            if (Self != Exe(folder) || Path.GetFileName(installed) != "Peek.exe" ||
                File.GetAttributes(folder).HasFlag(FileAttributes.ReparsePoint)) throw new InvalidDataException();
            var previous = FileVersionInfo.GetVersionInfo(installed);
            var oldVersion = $"{previous.FileMajorPart}.{previous.FileMinorPart}.{previous.FileBuildPart}";
            var release = PeekUpdate.Verify(File.ReadAllBytes(Info(folder)), oldVersion, Current);
            var staged = Path.Combine(folder,"replacement.exe");
            File.Copy(Self,staged);
            release.CheckExe(staged);
            using var signal = EventWaitHandle.OpenExisting(EventName(id));
            signal.Set();
            if (!parent.WaitForExit(30000)) return true;
            try
            {
                File.Replace(staged,installed,Backup(folder));
                try
                {
                    using var child = Start(installed,"--updated",Environment.ProcessId.ToString(),id);
                }
                catch
                {
                    File.Replace(Backup(folder), installed, null);
                    throw;
                }
            }
            catch
            {
                if (File.Exists(installed)) Start(installed).Dispose();
                throw;
            }
        }
        catch (Exception)
        {
            MessageBox.Show("更新未完成。请退出一眼后从发布页手动安装。","一眼");
        }
        return true;
    }
}
