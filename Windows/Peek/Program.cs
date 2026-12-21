using System.Runtime.InteropServices;
using System.Windows.Interop;
using Microsoft.Win32;
using Drawing = System.Drawing;

namespace Peek;

internal static class Program
{
    [STAThread]
    public static void Main(string[] args)
    {
        if (InstallUpdate.Handle(args)) return;
        CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("zh-CN");
        CultureInfo.CurrentUICulture = CultureInfo.CurrentCulture;
        using var single = new Mutex(true, @"Local\Peek.YiYan.Windows", out bool first);
        if (!first)
        {
            MessageBox.Show("一眼已在运行。请点击系统托盘中的一眼图标显示浮窗。", "一眼");
            return;
        }
        var storage = new Storage(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Peek", "settings.json"));
        Preferences prefs;
        try { prefs = storage.Load(); }
        catch (Exception e)
        {
            MessageBox.Show("读取本地设置失败，已保留原文件。\n%LOCALAPPDATA%\\Peek\\settings.json\n" + e.Message, "一眼");
            return;
        }
        var app = new Application { ShutdownMode = ShutdownMode.OnMainWindowClose };
        app.Resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("pack://application:,,,/Theme.xaml") });
        app.Run(new Ticker(storage, prefs));
        GC.KeepAlive(single);
    }
}

internal sealed partial class Ticker : PanelWindow
{
    readonly Storage store;
    Preferences prefs;
    Security? security;
    Quote? quote;
    Settings settings = new();
    Position position = new([], new Fees(0,5,false), false);
    bool failed, busy, quitting, inspecting, expanded, modal;
    string status = "";
    DateTime next;
    CancellationTokenSource? request, lookup;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(1) };
    enum Page { Watch, Search, Holdings, Form }
    Page page;
    Action? back;
    PanelWindow? options;
    Action? updateRule;
    readonly Forms.NotifyIcon tray = new();
    readonly Forms.ContextMenuStrip menu = new();
    readonly Drawing.Icon icon, badge;
    IntPtr handle;
    bool registered;

    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr handle);

    internal Ticker(Storage storage, Preferences initial)
    {
        store = storage;
        prefs = initial;
        security = Security.Parse(prefs.Current);
        icon = Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!) ?? Drawing.SystemIcons.Application;
        badge = MarkedIcon(icon);
        UpdateTray();
        tray.ContextMenuStrip = menu;
        tray.Visible = true;
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Toggle(); };
        tray.BalloonTipClicked += (_, _) => OpenOptions(1);
        menu.Opening += (_, e) => { BuildMenu(); e.Cancel = false; };
        SourceInitialized += (_, _) => {
            handle = new WindowInteropHelper(this).Handle;
            HwndSource.FromHwnd(handle)?.AddHook(Messages);
            Hotkey(prefs.Shortcut);
        };
        Closing += (_, e) => {
            if (quitting || Dispatcher.HasShutdownStarted) return;
            e.Cancel = true;
            HideAll();
        };
        Closed += (_, _) => {
            quitting = true;
            updateLifetime.Cancel();
            timer.Stop();
            request?.Cancel();
            lookup?.Cancel();
            Hotkey(false);
            tray.Visible = false;
            tray.Dispose();
            menu.Dispose();
            badge.Dispose();
            icon.Dispose();
        };
        PreviewKeyDown += Shortcuts;
        MouseRightButtonUp += (_, e) => {
            if (page == Page.Watch) { e.Handled = true; OpenOptions(0); }
        };
        timer.Tick += (_, _) => Tick();
        Loaded += (_, _) => { StartUpdates(); timer.Start(); Tick(); };
        if (security == null) Search();
        else { Restore(); Draw(); }
    }

    static Drawing.Icon MarkedIcon(Drawing.Icon original)
    {
        using var bitmap = new Drawing.Bitmap(32,32);
        using (var graphics = Drawing.Graphics.FromImage(bitmap))
        {
            graphics.DrawIcon(original, new Drawing.Rectangle(0,0,32,32));
            graphics.SmoothingMode = Drawing.Drawing2D.SmoothingMode.AntiAlias;
            graphics.FillEllipse(Drawing.Brushes.White, 16,0,16,16);
            graphics.FillEllipse(Drawing.Brushes.Red, 18,2,12,12);
        }
        var h = bitmap.GetHicon();
        try { using var image = Drawing.Icon.FromHandle(h); return (Drawing.Icon)image.Clone(); }
        finally { DestroyIcon(h); }
    }

    IntPtr Messages(IntPtr hwnd, int msg, IntPtr wp, IntPtr lp, ref bool handled)
    {
        if (msg == 0x312 && wp == 1) { handled = true; Dispatcher.InvokeAsync(Toggle); }
        if (msg == 0x218 && wp is 7 or 18) Dispatcher.InvokeAsync(() => {
            CancelRequest();
            Tick();
        });
        if (msg == 0x7E) Dispatcher.InvokeAsync(KeepVisible);
        return IntPtr.Zero;
    }

    void Hotkey(bool on)
    {
        if (on && !registered) registered = RegisterHotKey(handle, 1, 0x4003, 0x47); // Ctrl+Alt+G, no repeat
        if (!on && registered) { UnregisterHotKey(handle, 1); registered = false; }
    }

    void Shortcuts(object sender, KeyEventArgs e)
    {
        if (modal) return;
        if (e.Key == Key.Escape && back != null) { e.Handled = true; back(); return; }
        if (Keyboard.Modifiers is not (ModifierKeys.Control or (ModifierKeys.Control | ModifierKeys.Shift))) return;
        e.Handled = true;
        switch (e.Key)
        {
            case Key.Q: Quit(); break;
            case Key.W: if (sender == options) options?.Close(); else HideAll(); break;
            case Key.OemComma: OpenOptions(0); break;
            case Key.Add: case Key.OemPlus: Zoom(5); break;
            case Key.Subtract: case Key.OemMinus: Zoom(-5); break;
            default: e.Handled = false; break;
        }
    }

    void UpdateTray()
    {
        tray.Icon = prefs.Unread || available != null ? badge : icon;
        tray.Text = available != null
            ? (prefs.Unread ? "一眼 · 有到价提醒和新版本，右键查看" : "一眼 · 有新版本，右键查看")
            : prefs.Unread ? "一眼 · 有到价提醒，右键查看" : "一眼 · 单击显示或隐藏，右键打开菜单";
    }

    void BuildMenu()
    {
        while (menu.Items.Count > 0) menu.Items[0].Dispose();
        void Add(string label, Action click) => menu.Items.Add(label, null, (_, _) => Dispatcher.InvokeAsync(click));
        Add(IsVisible ? "隐藏盯盘窗口" : "显示盯盘窗口", Toggle);
        menu.Items.Add(new Forms.ToolStripSeparator());
        if (page == Page.Watch || security == null) Add("通用设置与备份…", () => OpenOptions(2));
        if (page == Page.Watch)
        {
            if (security?.IsUS != true) Add(prefs.Unread ? "● 到价提醒…" : "到价提醒…", () => OpenOptions(1));
            Add("浮窗外观…", () => OpenOptions(0));
            Add(prefs.Previous == null ? "低调模式" : "退出低调模式", () => Change(prefs.ToggleDiscreet()));
            Add("恢复默认外观", () => Change(prefs.ChangeLook(new()) with { ShowMarketChange = false }));
            menu.Items.Add(new Forms.ToolStripSeparator());
            Add("切换股票代码…", Search);
            Add("管理持仓…", Holdings);
            menu.Items.Add(new Forms.ToolStripSeparator());
        }
        if (page == Page.Watch || security == null)
            Add(available == null ? "检查更新…" : "● 新版本 " + available.Version + "…", ShowUpdate);
        Add("退出一眼", Quit);
    }

    void Quit() { if (!modal) { quitting = true; Close(); } }
    void Toggle() { if (!modal) { if (IsVisible) HideAll(); else Reveal(); } }
    void Reveal() { Show(); Activate(); KeepVisible(); }
    void HideAll()
    {
        if (modal) return;
        clickTimer.Stop();
        options?.Close();
        Hide();
        if (inspecting && page == Page.Watch) { inspecting = false; Draw(); }
    }

    bool Save(Preferences value)
    {
        try { store.Save(value); prefs = value; return true; }
        catch (Exception e)
        {
            MessageBox.Show("无法保存设置，本次修改未写入。\n" + e.Message, "一眼", MessageBoxButton.OK, MessageBoxImage.Warning);
            return false;
        }
    }

    string DisplayName => quote?.Name ?? prefs.Names.GetValueOrDefault(security!.Id, "等待报价");
    void Restore()
    {
        settings = prefs.Holdings.GetValueOrDefault(security!.Id) ?? new();
        position = settings.Parse(security, Now);
    }

    void CancelRequest()
    {
        request?.Cancel();
        request = null;
        busy = false;
        next = DateTime.MinValue;
    }

    void Tick()
    {
        CheckIfDue();
        if (security == null) return;
        if (Now >= next && !busy) Refresh();
        if (page == Page.Watch && status != Status(quote, failed, Now)) Draw();
        if (page == Page.Holdings) updateValue?.Invoke();
    }

    async void Refresh()
    {
        if (security == null || busy) return;
        using var cycle = new CancellationTokenSource();
        request = cycle;
        busy = true;
        Quote? result;
        try { result = await Quotes.Fetch(security, quote, cycle.Token); }
        catch (OperationCanceledException) when (cycle.IsCancellationRequested) { return; }
        catch (Exception) { result = null; }
        if (cycle.IsCancellationRequested || quitting) return;
        request = null;
        busy = false;
        failed = result == null;
        if (result != null)
        {
            quote = result;
            Receive(result);
        }
        next = security.IsUS
            ? Now.AddSeconds(failed ? 30 : USMarket.SessionAt(Now) == USSession.Closed ? 60 : 5)
            : Next(Now, failed);
        if (page == Page.Watch) Draw();
        else if (page == Page.Holdings) updateValue?.Invoke();
    }

    void Receive(Quote q)
    {
        if (!prefs.Alerts.TryGetValue(security!.Id, out var rule)) return;
        var (remaining, hit) = rule.Check(security, q, Now);
        if (hit == null) return;
        var updated = prefs.SetRule(security.Id, remaining) with {
            Latest = $"{security.Code} · {hit} · {q.Time:MM-dd HH:mm:ss}", Unread = true
        };
        // Disarm in memory even if storage is unavailable, so one hit cannot spam notifications.
        prefs = updated;
        Save(updated);
        UpdateTray();
        updateRule?.Invoke();
        tray.ShowBalloonTip(5000, "一眼", "已达到设定价位，请在系统托盘查看。", Forms.ToolTipIcon.Info);
    }

    const string StartupKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    static string Command => '"' + Environment.ProcessPath! + '"';
    static bool Login()
    {
        using var key = Registry.CurrentUser.OpenSubKey(StartupKey);
        return string.Equals(key?.GetValue("Peek.YiYan") as string, Command, StringComparison.OrdinalIgnoreCase);
    }
    static void SetLogin(bool enabled)
    {
        using var key = Registry.CurrentUser.CreateSubKey(StartupKey);
        if (enabled) key.SetValue("Peek.YiYan", Command);
        else key.DeleteValue("Peek.YiYan", false);
    }
}
