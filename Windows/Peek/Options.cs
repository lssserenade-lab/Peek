using Microsoft.Win32;

namespace Peek;

internal sealed partial class Ticker
{
    int tab;

    void OpenOptions(int target)
    {
        if (modal || page != Page.Watch && security != null) return;
        clickTimer.Stop();
        if (inspecting) { inspecting = false; Draw(); }
        if (!IsVisible) Reveal();
        if (options == null)
        {
            options = new PanelWindow {
                Title = "一眼设置", Owner = this, WindowStartupLocation = WindowStartupLocation.Manual,
                Left = Left + Math.Max(348,ActualWidth) + 14, Top = Top
            };
            options.PreviewKeyDown += (_, e) => {
                if (e.Key == Key.Escape) { options?.Close(); e.Handled = true; }
                else Shortcuts(options!,e);
            };
            options.Closed += (_, _) => { options = null; updateRule = null; renderUpdate = null; };
            OptionsPage(target);
            options.Show();
            options.KeepVisible();
            if (options.Left < Left + ActualWidth && Left - options.ActualWidth - 14 >= SystemParameters.VirtualScreenLeft)
            {
                options.Left = Left - options.ActualWidth - 14;
                options.KeepVisible();
            }
        }
        else OptionsPage(target);
        options.Activate();
    }

    void OptionsPage(int index)
    {
        if (options == null) return;
        tab = index;
        updateRule = null; renderUpdate = null;
        Button Tab(string label, int i)
        {
            var b = Btn(label,() => OptionsPage(i),plain:true);
            b.Padding = new(7,5,7,5);
            if (tab == i) b.Background = Brushes.White;
            return b;
        }
        var tabs = Box(Row(1,Tab("浮窗外观",0),Tab("到价提醒",1),Tab("通用",2)),ColorBrush("#E6E9EF"),9,3);
        tabs.HorizontalAlignment = HorizontalAlignment.Left;
        var header = Pair(tabs,Btn("完成",() => options?.Close()));
        var body = Col(16,header,tab switch {
            0 => AppearanceSettings(), 1 => AlertSettings(), _ => GeneralSettings()
        });
        body.Width = 310;
        options.Content = Box(new ScrollViewer {
            Content = body, MaxHeight = Math.Max(200,SystemParameters.WorkArea.Height - 60),
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto
        },Paper,18,19);
    }

    FrameworkElement AppearanceSettings()
    {
        if (security == null) return Note("请先选择一只股票。");
        var look = prefs.Look;
        void Set(Preferences p, bool rebuild = true)
        {
            if (Save(p)) Draw();
            if (rebuild) OptionsPage(0);
        }
        Button Mode(string title, Layout mode)
        {
            var b = Btn(title, () => Set(prefs.ChangeLook(prefs.Look with { Layout = mode })),look.Layout == mode,plain:true);
            b.Padding = new(0,6,0,6);
            return b;
        }
        Button Tile(string name, Surface kind)
        {
            bool selected = look.Surface == kind;
            Brush plate = kind switch {
                Surface.Dark => ColorBrush("#D627303E"), Surface.Clear => Brushes.Transparent,
                Surface.Light => ColorBrush("#C7FFFFFF"), _ => ColorBrush("#E8F2F4F7")
            };
            var sample = Box(Text("2.013",12,kind == Surface.Dark || kind == Surface.Clear && look.White
                ? Brushes.White : Ink,true),plate,6,5);
            sample.HorizontalAlignment = HorizontalAlignment.Center;
            sample.VerticalAlignment = VerticalAlignment.Center;
            var frame = Box(sample,new LinearGradientBrush(Color.FromRgb(172,212,232),Color.FromRgb(214,196,238),45),10);
            frame.Height = 45;
            frame.Width = 69;
            frame.BorderThickness = new(2);
            frame.BorderBrush = selected ? Blue : Brushes.Transparent;
            var title = Text(name,12,selected ? Blue : Muted);
            title.HorizontalAlignment = HorizontalAlignment.Center;
            var b = Btn(Col(4,frame,title),() => Set(prefs.ChangeLook(prefs.Look with { Surface = kind })),plain:true);
            b.Padding = new(0);
            return b;
        }
        Grid Adjust(string label, int value, int min, int max, Func<Look,int,Look> apply)
        {
            var percent = Text(value + "%",13,Muted);
            percent.TextAlignment = TextAlignment.Right;
            var slider = new Slider {
                Minimum = min, Maximum = max, TickFrequency = 5, IsSnapToTickEnabled = true, Value = value,
                SmallChange = 5, LargeChange = 10, VerticalAlignment = VerticalAlignment.Center, ToolTip = label
            };
            slider.ValueChanged += (_, _) => {
                int n = (int)Math.Round(slider.Value);
                percent.Text = n + "%";
                Set(prefs.ChangeLook(apply(prefs.Look,n)),false);
            };
            return Columns((65,Text(label)),(-1,slider),(48,percent));
        }
        var layouts = Box(Columns((-1,Mode("完整",Layout.Full)),(-1,Mode("单行",Layout.Line)),
            (-1,Mode("迷你",Layout.Mini))),ColorBrush("#E6E9EF"),10,3);
        var tiles = Columns((-1,Tile("磨砂",Surface.Glass)),(-1,Tile("浅雾",Surface.Light)),
            (-1,Tile("墨色",Surface.Dark)),(-1,Tile("无底",Surface.Clear)));
        var hint = look.Layout switch {
            Layout.Mini when prefs.Previous != null => "单击现价恢复原外观，双击查看详情",
            _ => "双击查看详情，右键调节外观"
        };
        return Col(13,layouts,look.Layout == Layout.Full
                ? Check("在现价右侧显示股票涨跌幅和涨跌额",prefs.ShowMarketChange,v => Set(prefs with { ShowMarketChange = v }))
                : look.Layout == Layout.Line
                ? Check("在现价和成本价后显示个人涨跌幅",prefs.ShowReturn,v => Set(prefs with { ShowReturn = v }))
                : Note(hint),tiles,
            look.Surface == Surface.Clear ? Check("使用浅色文字",look.White,
                white => Set(prefs.ChangeLook(prefs.Look with { White = white }))) : null,Divider(),
            Adjust("大小",look.Scale,55,150,(l,v) => l with { Scale = v }),
            Adjust("不透明度",look.Opacity,10,100,(l,v) => l with { Opacity = v }),
            Pair(Btn("恢复默认",() => Set(prefs.ChangeLook(new()) with { ShowMarketChange = false }),plain:true),
                Btn(prefs.Previous == null ? "低调模式" : "退出低调模式",() => Set(prefs.ToggleDiscreet()))));
    }

    FrameworkElement AlertSettings()
    {
        if (security == null) return Note("先选择一只股票，再设置到价提醒。");
        if (security.IsUS) return Note("美股暂不支持到价提醒。");
        var s = security;
        var high = Field("达到上限（元）");
        var low = Field("达到下限（元）");
        var result = Note("");
        var latest = Note("");
        void Fill()
        {
            prefs.Alerts.TryGetValue(s.Id,out var rule);
            high.Text = Raw(rule?.High);
            low.Text = Raw(rule?.Low);
            latest.Text = string.IsNullOrEmpty(prefs.Latest) ? "暂无触发记录" : prefs.Latest;
            if (prefs.Unread && Save(prefs with { Unread = false })) UpdateTray();
        }
        Fill();
        updateRule = () => { Fill(); result.Text = "已触发提醒，请查看最近记录。"; };
        void Commit(bool clear)
        {
            try
            {
                var rule = clear ? new Rule() : Rule.Parse(high.Text, low.Text, s);
                if (!Save(prefs.SetRule(s.Id,rule))) return;
                result.Foreground = Muted;
                result.Text = rule == new Rule() ? "已关闭本代码的提醒。" : "已保存，从下一次有效报价开始检查。";
                Fill();
            }
            catch (InvalidDataException e) { result.Foreground = Red; result.Text = e.Message; }
        }
        var submit = Btn("保存提醒",() => Commit(false),true);
        submit.IsDefault = true;
        return Col(13,Pair(Text(DisplayName,15,Ink,true),Note(s.Id)),InputRow("达到上限（元）",high),
            InputRow("达到下限（元）",low),
            Note("可只填一项。仅检查当前代码，交易时段内每个方向提醒一次，触发后自动清空。切换代码会暂停原代码的提醒。"),
            Pair(Btn("清空提醒",() => Commit(true)),submit),result,Divider(),
            Note("通知可能受系统设置影响，未读时托盘图标显示红点。"),Text("最近触发",13,Ink,true),latest);
    }

    FrameworkElement GeneralSettings()
    {
        var info = Note("");
        var startup = Check("登录 Windows 时打开一眼",false);
        try { startup.IsChecked = Login(); }
        catch (Exception) { startup.IsEnabled = false; info.Text = "无法访问当前用户的启动项。"; }
        startup.Click += (_, _) => {
            try { SetLogin(startup.IsChecked == true); info.Text = ""; }
            catch (Exception) { startup.IsChecked = !startup.IsChecked; info.Text = "无法更改启动项，请检查系统设置。"; }
        };
        var shortcut = Check("全局显示或隐藏浮窗　Ctrl + Alt + G",registered);
        if (!registered && prefs.Shortcut) info.Text = "快捷键被占用，请释放后重新开启。";
        shortcut.Click += (_, _) => {
            bool enable = shortcut.IsChecked == true;
            Hotkey(enable);
            if (!Save(prefs with { Shortcut = enable })) Hotkey(prefs.Shortcut);
            shortcut.IsChecked = registered;
            info.Text = enable && !registered ? "快捷键被占用，请释放后重新开启。" : "";
        };

        var outcome = Note("");
        void BackupFile(bool export)
        {
            if (modal || options == null) return;
            modal = true;
            outcome.Foreground = Muted;
            try
            {
                const string filter = "一眼持仓备份 (*.json)|*.json";
                if (export)
                {
                    var save = new SaveFileDialog { Filter = filter, FileName = $"一眼-持仓-{Now:yyyyMMdd}.json" };
                    if (save.ShowDialog(options) != true) return;
                    store.Export(save.FileName,prefs);
                    outcome.Text = $"已导出 {prefs.Holdings.Count} 个代码的持仓设置。";
                }
                else
                {
                    var open = new OpenFileDialog { Filter = filter };
                    if (open.ShowDialog(options) != true) return;
                    var items = store.Import(open.FileName);
                    int overwritten = items.Keys.Count(prefs.Holdings.ContainsKey);
                    string message = $"导入 {items.Count} 个代码的持仓设置？其中 {overwritten} 个同代码的记录和费率会被覆盖，其他代码保持不变。\n" +
                        string.Join("、",items.Keys.Order().Take(8)) + (items.Count > 8 ? "…" : "");
                    if (MessageBox.Show(options,message,"确认导入",MessageBoxButton.YesNo,MessageBoxImage.Question,
                        MessageBoxResult.No) != MessageBoxResult.Yes) return;
                    if (!Save(prefs.Merge(items))) return;
                    if (security != null) { Restore(); Draw(); }
                    outcome.Text = "已导入，切换到相应代码即可查看。";
                }
            }
            catch (Exception e)
            {
                outcome.Foreground = Red;
                outcome.Text = e is InvalidDataException ? e.Message : "操作失败，请检查备份格式或文件访问权限。";
            }
            finally { modal = false; }
        }
        return Col(13,startup,shortcut,info,Divider(),Text("本机持仓",14,Ink,true),
            Row(10,Btn("导出备份…",() => BackupFile(true)),Btn("导入备份…",() => BackupFile(false))),
            outcome,Note("与 Mac 版共用 JSON 备份格式。备份包含买入记录和费率，未加密，请妥善保管。"),
            Divider(),UpdateSection());
    }
}
