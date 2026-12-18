using System.Windows.Shapes;

namespace Peek;

internal sealed partial class Ticker
{
    readonly DispatcherTimer clickTimer = new() {
        Interval = TimeSpan.FromMilliseconds(Forms.SystemInformation.DoubleClickTime)
    };
    Point? origin, press;
    bool compactEvents;

    void Watch()
    {
        lookup?.Cancel();
        lookup = null;
        options?.Close();
        updateValue = null;
        page = Page.Watch;
        Draw();
    }

    void Change(Preferences nextPrefs)
    {
        if (modal || page != Page.Watch) return;
        clickTimer.Stop();
        options?.Close();
        inspecting = false;
        Save(nextPrefs);
        Draw();
        Reveal();
    }

    void Zoom(int step)
    {
        if (inspecting || page != Page.Watch) return;
        var style = prefs.Look;
        Save(prefs.ChangeLook(style with { Scale = Math.Clamp(style.Scale + step,55,150) }));
        Draw();
        if (options != null && tab == 0) OptionsPage(0);
    }

    void Draw()
    {
        if (page != Page.Watch || security == null) return;
        var style = inspecting ? new Look() : prefs.Look;
        bool dark = style.Surface == Surface.Dark || style.Surface == Surface.Clear && style.White;
        Brush ink = dark ? Brushes.White : Ink;
        Brush muted = dark ? ColorBrush("#C4CCD8") : Muted;
        Brush bg = style.Surface switch {
            Surface.Clear => ColorBrush("#01000000"), // Hit-testable even between digits.
            Surface.Light => ColorBrush("#BDFBFCFF"),
            Surface.Dark => ColorBrush("#CD191E27"),
            _ => new LinearGradientBrush(Color.FromArgb(248,250,251,253), Color.FromArgb(241,231,236,243), 110)
        };
        var now = Now;
        status = Status(quote, failed, now);
        bool valid = quote != null && !failed && quote.Usable(now);
        var estimate = valid ? position.Evaluate(quote, now) : null;
        var last = quote?.PriceText ?? "—";
        var changeInk = !valid ? muted : quote?.Change > 0 ? Red : quote?.Change < 0 ? Green : ink;
        var percent = quote?.ChangePercent is decimal pct ? Market.Show(pct,2,true) + "%" : "—";
        back = inspecting ? () => { inspecting = false; Draw(); } : null;
        bool compact = style.Layout != Layout.Full;
        Border card;
        if (compact)
        {
            bool line = style.Layout == Layout.Line;
            var price = Text(valid ? last : "—",17,ink,true);
            price.MinWidth = security.Fund ? 46 : 41;
            price.TextAlignment = TextAlignment.Right;
            var gain = estimate?.Percent == null ? "—" : Market.Show(estimate.Percent,2,true) + "%";
            var row = Row(6, price, line ? Text("/",13,muted) : null,
                line ? Text(Market.Show(position.Average,3),14,muted) : null,
                line && prefs.ShowReturn ? Text("  " + gain,13,ink,true) : null,
                security.IsUS ? Text(status,12,muted) : status == "交易中" ? null : Text(valid ? "◷" : "!",12,muted));
            card = Box(row,bg,line ? 12 : 8);
            card.Padding = line ? new(12,6,12,6) : new(6,3,6,3);
            card.ToolTip = status + " · 双击查看详情，右键调节外观";
            card.PreviewMouseLeftButtonDown += (_, e) => {
                e.Handled = true;
                clickTimer.Stop();
                if (e.ClickCount == 2)
                {
                    ReleaseMouseCapture();
                    press = null;
                    options?.Close();
                    inspecting = true;
                    Draw();
                }
                else
                {
                    press = e.GetPosition(this);
                    CaptureMouse();
                }
            };
            AttachCompactEvents();
        }
        else
        {
            var name = Btn(Pair(Text(DisplayName,15,ink,true), Row(3, Text(" " + security.Code,12,muted),
                new System.Windows.Shapes.Path { Data = Geometry.Parse(SearchIcon), Stroke = Blue, StrokeThickness = 1.5, Width = 18, Height = 18 })), Search, plain:true);
            name.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            name.ToolTip = "切换股票代码";
            var header = Pair(name, Row(0,
                inspecting ? IconButton("M2,2 L7,7 M2,7 H7 V2 M16,16 L11,11 M11,16 V11 H16",
                    "返回小窗", () => { inspecting = false; Draw(); },ink) : null,
                IconButton(UI.Half,"浮窗外观 (Ctrl+,)",() => OpenOptions(0),ink,true),
                IconButton(Pin,Topmost ? "取消置顶" : "窗口置顶",() => { Topmost = !Topmost; Draw(); },ink,Topmost),
                IconButton(Sliders,"管理持仓",Holdings,ink),
                IconButton(CloseIcon,"隐藏到系统托盘 (Ctrl+W)",HideAll,ink)));

            FrameworkElement Metric(string title, decimal? value, int digits, HorizontalAlignment align)
            {
                var metric = Col(2, Text(title,12,muted), Fit(Market.Show(value,digits),16,ink));
                metric.HorizontalAlignment = align;
                return metric;
            }
            var dot = new Ellipse { Width = 7, Height = 7, Fill = status == "交易中" ? Green :
                failed || status == "行情过期" ? Brushes.DarkOrange : muted };
            var footer = Pair(Row(7,dot,Text(status,11,muted),
                Text(quote == null ? "" : quote.Source+" · "+quote.TimestampText,11,muted)),
                IconButton(RefreshIcon, "刷新行情", Refresh,muted));
            var digits = quote?.PriceDigits ?? security.Digits;
            var price = Fit(last,security.IsUS ? 38 : 43,valid ? ink : muted);
            FrameworkElement prices;
            if (prefs.ShowMarketChange)
            {
                var basis = quote?.US?.Session == USSession.Post ? "相对当日常规收盘价" : "相对昨收";
                var rate = Fit(percent,20,changeInk);
                rate.HorizontalAlignment = HorizontalAlignment.Right;
                rate.ToolTip = "股票涨跌幅，" + basis;
                var delta = Fit(Market.Show(quote?.Change,digits,true),14,changeInk,false);
                delta.HorizontalAlignment = HorizontalAlignment.Right;
                delta.ToolTip = "股票涨跌额，" + basis;
                var cost = Columns((32,Text("成本",12,muted)),(-1,Fit(Market.Show(position.Average,3),14,ink,false)));
                cost.ToolTip = "含费成本";
                prices = Col(1,Columns((-1,price),(100,rate)),Columns((-1,cost),(100,delta)));
            }
            else
                prices = Columns((-1,price),(96,Metric("含费成本",position.Average,3,HorizontalAlignment.Right)));
            FrameworkElement profit;
            bool hasLots = position.Shares > 0;
            var eye = IconButton(prefs.ShowProfit ? ClosedEye : Eye, prefs.ShowProfit ? "隐藏卖出净盈亏" : "显示卖出净盈亏",
                () => { Save(prefs with { ShowProfit = !prefs.ShowProfit }); Draw(); },muted);
            if (!hasLots)
            {
                profit = Btn(Text("添加买入记录",13,ink), Holdings);
                profit.HorizontalAlignment = HorizontalAlignment.Center;
                if (dark) ((Button)profit).Background = ColorBrush("#28FFFFFF");
            }
            else if (quote != null && position.Lots.Any(l => l.Date > quote.TradeDay))
                profit = Text("报价早于买入日，等待新行情",13,muted);
            else if (!prefs.ShowProfit) profit = Columns((0,eye),(-1,Divider()));
            else
            {
                var result = estimate?.Profit == null ? "—" :
                    (security.IsUS ? (estimate.Profit > 0 ? "+$" : estimate.Profit < 0 ? "-$" : "$") + Market.Show(Math.Abs(estimate.Profit.Value)) : Market.Show(estimate.Profit,2,true)) + "   " + Market.Show(estimate.Percent,2,true) + "%";
                var amount = Fit(result,16,estimate?.Profit > 0 ? Red : estimate?.Profit < 0 ? Green : ink);
                amount.HorizontalAlignment = HorizontalAlignment.Right;
                profit = Columns((0,Row(4,Text("卖出净盈亏",13,muted),eye)),(-1,amount));
                profit.ToolTip = !valid ? "等待有效报价" : estimate?.Profit == null ? "当前没有可卖份额" :
                    security.IsUS ? "按全部持仓和所示美元报价估算，费用以本机设置为准" : "可卖部分按" + (estimate.FromBook ? "买盘" : "最新价") + "估算，已计入买卖费用";
            }
            var levels = security.IsUS
                ? Columns((-1,Metric("昨收",quote?.PreviousClose,digits,HorizontalAlignment.Left)),
                    (-1,Metric("今开",quote?.Open,digits,HorizontalAlignment.Right)))
                : Columns((-1,Metric("跌停价",quote?.Lower,security.Digits,HorizontalAlignment.Left)),
                    (-1,Metric("今开",quote?.Open,security.Digits,HorizontalAlignment.Center)),
                    (-1,Metric("涨停价",quote?.Upper,security.Digits,HorizontalAlignment.Right)));
            var body = Col(10,header,prices,profit,!hasLots || prefs.ShowProfit ? Divider() : null,levels,footer);
            if (hasLots)
            {
                var expand = IconButton(expanded ? "M4,11 L9,6 L14,11" : "M4,7 L9,12 L14,7",
                    expanded ? "收起持仓金额" : security.IsUS ? "展开持仓市值" : "展开当前市值和已锁定部分",() => { expanded = !expanded; Draw(); },muted);
                body.Children.Add(expand);
                if (expanded)
                {
                    var amounts = Columns((-1,Col(3,Text("当前市值",12,muted),Fit(Money(estimate?.Available,security),16,ink))),
                        (-1,Col(3,Text(security.IsUS ? "持仓成本" : "已锁定",12,muted),Fit(Money(security.IsUS ? position.Cost : estimate?.Locked,security),16,ink))));
                    amounts.ToolTip = security.IsUS ? "按全部持仓和所示美元报价计算" : "当前市值只计可卖份额，已锁定部分单独列出，均未扣卖出费用。";
                    body.Children.Add(amounts);
                }
            }
            body.Width = 310;
            card = Box(body,bg,20);
            card.Padding = new(19,15,19,position.Shares > 0 && !expanded ? 5 : 15);
        }
        if (!compact && prefs.Look.Layout != Layout.Full && origin == null && IsVisible) origin = new(Left,Top);
        if (compact && origin is Point anchor) { Left = anchor.X; Top = anchor.Y; origin = null; }
        if (prefs.Look.Layout == Layout.Full) origin = null;
        card.LayoutTransform = new ScaleTransform(style.Scale / 100d,style.Scale / 100d);
        Opacity = style.Opacity / 100d;
        Content = card;
    }

    static string Money(decimal? value, Security s) => value.HasValue ? s.CurrencySign + Market.Show(value) : "—";

    void AttachCompactEvents()
    {
        if (compactEvents) return;
        compactEvents = true;
        clickTimer.Tick += (_, _) => {
            clickTimer.Stop();
            if (IsVisible && !inspecting && prefs.Previous != null && page == Page.Watch)
                Change(prefs.ToggleDiscreet());
        };
        MouseMove += (_, e) => {
            if (press == null || e.LeftButton != MouseButtonState.Pressed || (e.GetPosition(this) - press.Value).Length < 3) return;
            press = null;
            ReleaseMouseCapture();
            DragMove();
        };
        MouseLeftButtonUp += (_, _) => {
            if (press == null) return;
            press = null;
            ReleaseMouseCapture();
            if (prefs.Previous != null) clickTimer.Start();
        };
    }
}
