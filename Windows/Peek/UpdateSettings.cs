using System.Diagnostics;

namespace Peek;

internal sealed partial class Ticker
{
    readonly CancellationTokenSource updateLifetime = new();
    PeekUpdate? available;
    byte[]? signedUpdate;
    string updateStatus = "";
    bool updateBusy, updateFailed;
    DateTimeOffset nextCheck;
    Action? renderUpdate;

    void ShowUpdate()
    {
        OpenOptions(2);
        if (available == null) CheckUpdates(true);
    }

    void StartUpdates()
    {
        if (prefs.AvailableUpdate is { } data)
        {
            try
            {
                var saved = PeekUpdate.Verify(data, InstallUpdate.Current);
                if (saved.Version != prefs.SkippedVersion) { available = saved; signedUpdate = data; }
            }
            catch (Exception) { /* Discard stale or unverifiable cached notices. */ }
        }
        UpdateTray();
        var elapsed = DateTimeOffset.UtcNow - prefs.LastUpdateCheck;
        if (elapsed >= TimeSpan.Zero && elapsed < TimeSpan.FromDays(1))
            nextCheck = prefs.LastUpdateCheck.AddDays(1);
        CheckIfDue();
    }

    void CheckIfDue()
    {
        if (prefs.AutoCheckUpdates && !updateBusy && DateTimeOffset.UtcNow >= nextCheck)
            CheckUpdates(false);
    }

    void UpdateState(string message, bool failed = false)
    {
        updateStatus = message;
        updateFailed = failed;
        renderUpdate?.Invoke();
    }

    async void CheckUpdates(bool manual)
    {
        if (updateBusy || quitting) return;
        updateBusy = true;
        nextCheck = DateTimeOffset.UtcNow.AddHours(1);
        UpdateState("正在检查更新…");
        try
        {
            var data = await PeekUpdate.Check(InstallUpdate.Current, updateLifetime.Token);
            if (quitting) return;
            var item = data == null ? null : PeekUpdate.Verify(data, InstallUpdate.Current);
            var now = DateTimeOffset.UtcNow;
            available = manual || item?.Version != prefs.SkippedVersion ? item : null;
            signedUpdate = data;
            nextCheck = now.AddDays(1);
            var updated = prefs with { AvailableUpdate = data, LastUpdateCheck = now };
            // A background network check must never raise a settings dialog.
            try { store.Save(updated); prefs = updated; }
            catch (Exception) { }
            UpdateState(manual && item == null ? "已是最新版本。" : "");
        }
        catch (Exception ex)
        {
            if (!quitting) UpdateState(manual ? ex is InvalidDataException ? ex.Message :
                "检查失败，请检查网络或访问发布页。" : "",manual);
        }
        finally
        {
            updateBusy = false;
            if (!quitting) { UpdateTray(); renderUpdate?.Invoke(); }
        }
    }

    async void ApplyUpdate()
    {
        if (available == null || signedUpdate == null || updateBusy || quitting || modal) return;
        updateBusy = true;
        UpdateState("正在下载，验证后将自动重启…");
        try
        {
            var progress = new Progress<int>(percent => {
                if (updateBusy && !quitting && !modal)
                    UpdateState(percent == 100 ? "正在验证安装包…" : $"正在下载 {percent}% · 验证后将自动重启");
            });
            bool HandOff()
            {
                if (modal || quitting || (security != null && page != Page.Watch)) return false;
                modal = true;
                IsEnabled = false;
                if (options != null) options.IsEnabled = false;
                UpdateState("正在准备重启…");
                return true;
            }
            await InstallUpdate.Prepare(available,signedUpdate,progress,HandOff,updateLifetime.Token);
            modal = false;
            Quit();
        }
        catch (Exception ex)
        {
            if (quitting) return;
            if (!IsEnabled)
            {
                modal = false;
                IsEnabled = true;
                if (options != null) options.IsEnabled = true;
            }
            updateBusy = false;
            UpdateState(ex is InvalidDataException ? ex.Message : "更新未完成，请检查网络和文件夹权限，或手动下载。",true);
        }
    }

    FrameworkElement UpdateSection()
    {
        var section = new StackPanel();
        void Render()
        {
            var check = Btn("检查更新",() => CheckUpdates(true));
            check.IsEnabled = !updateBusy;
            var auto = Check("每天自动检查更新",prefs.AutoCheckUpdates);
            auto.Click += (_,_) => {
                if (!Save(prefs with { AutoCheckUpdates = auto.IsChecked == true })) auto.IsChecked = prefs.AutoCheckUpdates;
                CheckIfDue();
            };
            FrameworkElement? offer = null;
            if (available is { } item)
            {
                var skip = Btn("忽略此版本",() => {
                    if (!Save(prefs with { SkippedVersion = item.Version, AvailableUpdate = null })) return;
                    available = null;
                    signedUpdate = null;
                    UpdateTray();
                    UpdateState("已忽略此版本。手动检查可再次查看。");
                },plain:true);
                var install = Btn("立即更新并重启",ApplyUpdate,true);
                skip.IsEnabled = install.IsEnabled = !updateBusy;
                var notes = new ScrollViewer { Content = Note(item.Notes), MaxHeight = 65,
                    VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
                offer = Box(Col(8,Text($"发现新版本 {item.Version}",14,Blue,true),notes,Pair(skip,install)),Soft,10,10);
            }
            var info = Note(updateStatus);
            if (updateFailed) info.Foreground = Red;
            var link = Btn("前往 GitHub 发布页",() => {
                try { Process.Start(new ProcessStartInfo(PeekUpdate.Releases + "/latest") { UseShellExecute = true }); }
                catch (Exception) { UpdateState("无法打开浏览器。",true); }
            },plain:true);
            link.Foreground = Blue;
            link.HorizontalAlignment = HorizontalAlignment.Left;
            section.Children.Clear();
            section.Children.Add(Col(8,Pair(Text("一眼 · Windows " + InstallUpdate.Current,14,Ink,true),check),
                auto,offer,string.IsNullOrEmpty(updateStatus) ? null : info,link));
        }
        renderUpdate = Render;
        Render();
        return section;
    }
}
