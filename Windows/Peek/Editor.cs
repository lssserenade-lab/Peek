using System.Windows.Media.Imaging;

namespace Peek;

internal sealed partial class Ticker
{
    void ShowPage(Page target, FrameworkElement body, double width, Action? cancel, Control? focus = null)
    {
        clickTimer.Stop();
        options?.Close();
        if (page == Page.Watch && prefs.Look.Layout != Layout.Full && origin == null && IsVisible)
            origin = new Point(Left,Top);
        page = target;
        if (target != Page.Holdings) updateValue = null;
        back = cancel;
        Opacity = 1;
        body.Width = width;
        Content = Box(body,Paper,18,19);
        if (IsLoaded && !IsVisible) Reveal();
        if (focus != null) Dispatcher.InvokeAsync(() => focus.Focus(), DispatcherPriority.Input);
    }

    void Search()
    {
        if (modal) return;
        bool first = security == null;
        var input = Field("如 600519、AAPL 或 QQQ", max:12);
        input.FontSize = 17;
        input.Height = 39;
        var result = Box(Note("支持沪深 A 股、部分 ETF、北交所 920 股票和美股"),Soft,10,11);
        result.MinHeight = 68;
        Quote? preview = null;
        Button confirm = null!;
        confirm = Btn(first ? "开始盯盘" : "切换", () => {
            if (preview == null || !preview.Usable(Now)) { Query(); return; }
            if (!Save(prefs.Select(preview))) return;
            CancelRequest();
            security = preview.Security;
            quote = preview;
            expanded = failed = false;
            next = Now.AddSeconds(3);
            Restore();
            Watch();
        },true);
        confirm.IsDefault = true;
        confirm.IsEnabled = false;

        async void Query()
        {
            lookup?.Cancel();
            lookup = null;
            confirm.IsEnabled = false;
            preview = null;
            var target = Security.Parse(input.Text);
            if (target == null || target == security)
            {
                result.Child = Note(target != null ? "正在查看 " + DisplayName :
                    input.Text.Trim() == "" ? "支持沪深 A 股、部分 ETF、北交所 920 股票和美股" :
                    input.Text.All(char.IsAsciiDigit) && input.Text.Length < 6 ? "请输入完整的 6 位代码" : "请核对代码和交易所，暂不支持该格式");
                return;
            }
            result.Child = Note("正在查询…");
            using var search = new CancellationTokenSource();
            lookup = search;
            try
            {
                await Task.Delay(250, search.Token);
                while (!search.IsCancellationRequested)
                {
                    var q = await Quotes.Fetch(target, preview, search.Token);
                    if (search.IsCancellationRequested) return;
                    if (q == null) break;
                    preview = q;
                    result.Child = Col(4,Pair(Text(q.Name,15,Ink,true),Text(q.PriceText,18,Ink,true)),
                        Pair(Text(target.Id,12,Muted),Text((target.IsUS ? Status(q,false,Now)+" · " : "") + q.Source+" · "+q.TimestampText,11,Muted)));
                    confirm.IsEnabled = true;
                    await Task.Delay(5000, search.Token);
                }
            }
            catch (OperationCanceledException) when (search.IsCancellationRequested) { return; }
            catch (Exception) { /* Network errors are retryable. */ }
            finally { if (lookup == search) lookup = null; }
            if (search.IsCancellationRequested) return;
            confirm.IsEnabled = false;
            preview = null;
            result.Child = Pair(Note("暂无有效报价，请核对代码或网络。"),Btn("重试",Query));
        }

        input.TextChanged += (_, _) => Query();
        FrameworkElement title = first ? Row(9,new Image {
            Width = 42, Height = 42, Source = new BitmapImage(new Uri("pack://application:,,,/Icon.png"))
        },Text("欢迎使用一眼",18,Ink,true)) : Text("切换股票代码",17,Ink,true);
        var recent = Col(3);
        if (!first && prefs.Recent.Length > 0)
        {
            recent.Children.Add(Note("最近查看"));
            foreach (var id in prefs.Recent)
            {
                var b = Btn(Pair(Text(prefs.Names.GetValueOrDefault(id,id)),Text(id + "  ↖",12,Muted)),
                    () => input.Text = Security.Parse(id)!.Code,plain:true);
                b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                recent.Children.Add(b);
            }
        }
        var body = Col(14,Pair(title,first ? IconButton(CloseIcon,"退出一眼",Quit) : Btn("取消",Watch,plain:true)),
            first ? Note("输入证券代码，再核对名称。美股按美元计价，报价可能延迟。") : null,
            Col(5,Text("证券代码",12,Muted), input), result, recent.Children.Count > 0 ? recent : null,
            Pair(Note(first ? "右键托盘图标可打开设置" : "每个代码的持仓单独保存"), confirm));
        ShowPage(Page.Search,body,310,first ? null : Watch,input);
    }

    Action? updateValue;

    void Holdings()
    {
        if (modal || security == null) return;
        var s = security;
        var cfg = Btn(s.Fund && s.Code != "588260" ? "交易设置" : "手续费",FeesForm,plain:true);
        var head = Pair(Text("当前持仓",17,Ink,true),Row(12,cfg,Btn("完成",Watch)));
        var qty = position.Shares;
        var value = Text("",17,Ink,true);
        updateValue = () => {
            decimal? total = qty == 0 ? 0 : !failed && quote?.Usable(Now) == true &&
                position.Lots.All(l => l.Date <= quote.TradeDay) ? quote.Last * qty : null;
            value.Text = Market.Show(total);
        };
        updateValue();
        FrameworkElement Stat(string label, string v) => Col(4,Note(label),Fit(v,17));
        var summary = Box(Col(12,Pair(Text(DisplayName,14,Ink,true),Note(s.Id)),Columns(
            (-1,Stat(s.Fund ? "持仓份额" : "持仓股数",Market.Show(qty,0))),
            (-1,Stat("含费成本价",Market.Show(position.Average,3))),
            (-1.25,Col(4,Note("总市值（"+s.Currency+"）"),new Viewbox {
                StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, Child = value
            })))),Soft,14,14);

        var actions = Pair(Row(8,Text("买入记录",14,Ink,true),Note(position.Lots.Count + " 笔")),
            Btn("＋ 新增买入",() => Purchase(null),true));
        var table = new ListBox {
            Background = Brushes.White, BorderThickness = new(0), MaxHeight = 240,
            HorizontalContentAlignment = HorizontalAlignment.Stretch, MinHeight = 40
        };
        ScrollViewer.SetHorizontalScrollBarVisibility(table,ScrollBarVisibility.Disabled);
        ScrollViewer.SetVerticalScrollBarVisibility(table,ScrollBarVisibility.Auto);
        var indices = Enumerable.Range(0,position.Lots.Count)
            .OrderByDescending(i => position.Lots[i].Date).ThenByDescending(i => i).ToArray();
        // Keep the list virtualized even for a 5,000-lot archive.
        table.ItemsSource = indices;
        var template = new DataTemplate();
        var factory = new FrameworkElementFactory(typeof(ContentControl));
        factory.SetBinding(ContentControl.ContentProperty, new System.Windows.Data.Binding {
            Converter = new LotRow(position.Lots,s)
        });
        template.VisualTree = factory;
        table.ItemTemplate = template;
        table.SelectionChanged += (_, _) => { if (table.SelectedItem is int i) Purchase(i); };
        var labels = Box(RecordLine("买入日期","成交价",s.Fund ? "份额" : "股数","成交金额",Muted),Brushes.White,8,7);
        var list = Col(2,labels,table);
        FrameworkElement empty = Box(Note("暂无持仓"),Brushes.White,10,18);
        ShowPage(Page.Holdings,Col(15,head,summary,actions,qty > 0 ? list : empty),400,Watch);
    }

    static Grid RecordLine(string day, string price, string quantity, string amount, Brush ink)
    {
        var g = Columns((94,Fit(day,13,ink,false)),(75,Fit(price,13,ink,false)),
            (80,Fit(quantity,13,ink,false)),(110,Fit(amount,13,ink,false)));
        g.Height = 32;
        return g;
    }

    sealed class LotRow(IReadOnlyList<Lot> lots, Security s) : System.Windows.Data.IValueConverter
    {
        public object Convert(object value, Type type, object parameter, CultureInfo culture)
        {
            if (value is not int i) return "";
            var l = lots[i];
            var row = RecordLine(l.Date.ToString("yyyy-MM-dd"),Market.Show(l.Price,s.IsUS ? 4 : s.Digits),Market.Show(l.Quantity,0),Market.Show(l.Gross),Ink);
            row.ToolTip = "编辑买入 · 实扣买入费 " + (l.ActualFee == null ? "自动估算" : Money(l.ActualFee,s));
            return row;
        }
        public object ConvertBack(object value, Type type, object parameter, CultureInfo culture) => throw new NotSupportedException();
    }

    static Grid InputRow(string label, FrameworkElement field) => Columns((-1,Text(label)),(165,field));

    void Apply(Settings updated)
    {
        var parsed = updated.Parse(security!,Now);
        if (!Save(prefs.Merge(new() { [security!.Id] = updated }))) return;
        settings = updated;
        position = parsed;
        Holdings();
    }

    void Purchase(int? index)
    {
        var lot = index.HasValue ? position.Lots[index.Value] : null;
        var s = security!;
        var today = s.TradeDay(Now);
        var initial = lot?.Date ?? today;
        while (!s.ValidDay(initial)) initial = initial.AddDays(-1);
        var date = new DatePicker {
            DisplayDateEnd = today, SelectedDate = initial,
            Language = System.Windows.Markup.XmlLanguage.GetLanguage("zh-CN"), ToolTip = "买入日期"
        };
        var price = Field("成交价",Raw(lot?.Price));
        var qty = Field("数量",lot?.Quantity.ToString() ?? "");
        var fee = Field("实扣买入费",Raw(lot?.ActualFee));
        var error = Note("");
        error.Foreground = Red;
        var total = Text("—",15,Ink,true);
        void Calculate()
        {
            total.Text = Number(price.Text) is decimal p && p > 0 && p <= s.MaxPurchasePrice &&
                int.TryParse(qty.Text,out int n) && n is > 0 and <= 1000000000 ? Money(Cents(p*n),s) : "—";
        }
        price.TextChanged += (_, _) => Calculate();
        qty.TextChanged += (_, _) => Calculate();
        Calculate();
        void Commit(bool delete)
        {
            try
            {
                var entries = position.Lots.Select(l => l.Entry).ToList();
                if (delete)
                {
                    modal = true;
                    try
                    {
                        if (MessageBox.Show(this,"从持仓中移除这笔记录？","一眼",MessageBoxButton.YesNo,
                            MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes) return;
                    }
                    finally { modal = false; }
                    entries.RemoveAt(index!.Value);
                }
                else
                {
                    var input = Lot.Read(date.SelectedDate?.ToString("yyyyMMdd") ?? "",price.Text.Trim(),
                        qty.Text.Trim(),fee.Text.Trim(),Now,s);
                    if (index.HasValue) entries[index.Value] = input.Entry;
                    else entries.Add(input.Entry);
                }
                Apply(settings with { Entries = string.Join("\n",entries) });
            }
            catch (InvalidDataException e) { error.Text = e.Message; }
        }
        var submit = Btn("保存",() => Commit(false),true);
        submit.IsDefault = true;
        var body = Col(14,Text(lot == null ? "新增买入" : "编辑买入",17,Ink,true),
            InputRow(s.IsUS ? "美东交易日":"买入日期",date),InputRow("成交价（"+s.Currency+"）",price),
            InputRow((lot == null ? "买入数量" : "剩余数量") + "（" + security!.Unit + "）",qty),
            Pair(Text("成交金额"),total),Divider(),InputRow("实扣买入费（"+s.Currency+"）",fee),Note("选填，留空时按手续费设置估算。"),
            error,Pair(lot == null ? Text("") : Btn(Text("移除记录",13,Red),() => Commit(true),plain:true),
                Row(10,Btn("取消",Holdings),submit)));
        ShowPage(Page.Form,body,355,Holdings,price);
    }

    void FeesForm()
    {
        var s = security!;
        var commission = "每万"+s.Currency+"佣金";
        var rate = Field(commission,settings.Rate);
        var min = Field("单笔费用",settings.Minimum);
        var canSet = security!.Fund && security.Code != "588260";
        var same = Check("支持当日买卖（T+0）",settings.SameDay == true);
        var error = Note("");
        error.Foreground = Red;
        var save = Btn("保存",() => {
            try { Apply(settings with { Rate = rate.Text.Trim(), Minimum = min.Text.Trim(),
                SameDay = canSet ? same.IsChecked : settings.SameDay }); }
            catch (InvalidDataException e) { error.Text = e.Message; }
        },true);
        save.IsDefault = true;
        var body = Col(14,Text(canSet ? "交易设置" : "手续费",17,Ink,true),
            InputRow("每笔估算或最低（"+s.Currency+"）",min),InputRow(commission+"（选填）",rate),
            Note(s.IsUS ? "美元计价，留空按零费用估算。按全部持仓计算，不判断实际可卖数量。":"单笔费用留空按 5 元计算。未填佣金费率时，按固定金额估算。"),
            canSet ? same : null, canSet ? Note("仅在确认该 ETF 支持当日卖出时开启。") : null,
            !s.IsUS && !security.Fund ? Note("另估算双向过户费 0.01‰ 和卖出印花税 0.5‰。") : null,
            Note("已填写的实扣买入费优先使用。卖出按一笔估算。"),error,
            Pair(Text(""),Row(10,Btn("取消",Holdings),save)));
        ShowPage(Page.Form,body,355,Holdings,min);
    }
}
