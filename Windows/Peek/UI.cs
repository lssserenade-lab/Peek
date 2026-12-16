global using System;
global using System.Collections.Generic;
global using System.Globalization;
global using System.IO;
global using System.Linq;
global using System.Threading;
global using System.Threading.Tasks;
global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Input;
global using System.Windows.Media;
global using System.Windows.Threading;
global using static Peek.UI;
global using static Peek.Market;
global using Forms = System.Windows.Forms;
using System.Windows.Interop;
using System.Runtime.InteropServices;
using System.Windows.Automation;
using System.Windows.Shapes;

namespace Peek;

internal static class UI
{
    internal static readonly Brush Ink = ColorBrush("#222731"), Muted = ColorBrush("#68717F"),
        Blue = ColorBrush("#0878EB"), Red = ColorBrush("#DC3545"), Green = ColorBrush("#089C72"),
        Soft = ColorBrush("#E6F1FE"), Paper = ColorBrush("#F6F7F9");
    internal static SolidColorBrush ColorBrush(string color)
    {
        var b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
        b.Freeze();
        return b;
    }

    internal static TextBlock Text(string text, double size = 13, Brush? brush = null, bool bold = false) => new() {
        Text = text, FontSize = size, Foreground = brush ?? Ink,
        FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
        VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis
    };
    internal static TextBlock Note(string text)
    {
        var t = Text(text, 12, Muted);
        t.TextWrapping = TextWrapping.Wrap;
        t.LineHeight = 19;
        return t;
    }
    internal static Viewbox Fit(string value, double size, Brush? brush = null, bool bold = true) => new() {
        StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left,
        Child = Text(value, size, brush, bold)
    };
    internal static Border Box(UIElement child, Brush background, double radius = 10, double pad = 0) => new() {
        Background = background, CornerRadius = new(radius), Padding = new(pad), Child = child
    };
    internal static Border Divider() => new() { Height = 1, Background = ColorBrush("#21828B97") };

    static StackPanel Stack(Orientation direction, double gap, params FrameworkElement?[] children)
    {
        var panel = new StackPanel { Orientation = direction, VerticalAlignment = VerticalAlignment.Center };
        foreach (var child in children.OfType<FrameworkElement>())
        {
            if (panel.Children.Count > 0)
                child.Margin = direction == Orientation.Horizontal ? new(gap,0,0,0) : new(0,gap,0,0);
            panel.Children.Add(child);
        }
        return panel;
    }
    internal static StackPanel Col(double gap, params FrameworkElement?[] items) => Stack(Orientation.Vertical, gap, items);
    internal static StackPanel Row(double gap, params FrameworkElement?[] items) => Stack(Orientation.Horizontal, gap, items);
    internal static Grid Columns(params (double Width, FrameworkElement Child)[] items)
    {
        var g = new Grid();
        foreach (var (w, c) in items)
        {
            Grid.SetColumn(c, g.ColumnDefinitions.Count);
            g.ColumnDefinitions.Add(new ColumnDefinition {
                Width = w == 0 ? GridLength.Auto : w < 0 ? new(-w, GridUnitType.Star) : new(w)
            });
            g.Children.Add(c);
        }
        return g;
    }
    internal static Grid Pair(FrameworkElement left, FrameworkElement right) => Columns((-1, left), (0, right));

    internal static Button Btn(object content, Action click, bool primary = false, bool plain = false)
    {
        var b = new Button { Content = content, Foreground = primary ? Brushes.White : Ink, FontSize = 13 };
        if (primary) b.Background = Blue;
        if (plain) { b.Background = Brushes.Transparent; b.Padding = new(3); }
        b.Click += (_, _) => click();
        return b;
    }
    internal static Button IconButton(string geometry, string hint, Action click, Brush? ink = null, bool fill = false)
    {
        var glyph = new System.Windows.Shapes.Path {
            Data = Geometry.Parse(geometry), Stroke = ink ?? Ink, StrokeThickness = 1.45,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round,
            Fill = fill ? ink ?? Ink : null, Width = 18, Height = 18
        };
        var b = Btn(glyph, click, plain: true);
        b.ToolTip = hint;
        AutomationProperties.SetName(b, hint);
        return b;
    }
    internal static TextBox Field(string label, string value = "", int max = 16)
    {
        var field = new TextBox { Text = value, MaxLength = max, MinHeight = 32, ToolTip = label };
        AutomationProperties.SetName(field, label);
        return field;
    }
    internal static CheckBox Check(string label, bool value, Action<bool>? onChange = null)
    {
        var check = new CheckBox { Content = label, IsChecked = value, Foreground = Ink,
            VerticalContentAlignment = VerticalAlignment.Center, FontSize = 13 };
        check.Click += (_, _) => onChange?.Invoke(check.IsChecked == true);
        return check;
    }

    internal const string CloseIcon = "M4,4 L14,14 M4,14 L14,4";
    internal const string Sliders = "M2,4 H5 M9,4 H16 M2,9 H10 M14,9 H16 M2,14 H4 M8,14 H16 M5,4 A2,2 0 1 0 9,4 A2,2 0 1 0 5,4 M10,9 A2,2 0 1 0 14,9 A2,2 0 1 0 10,9 M4,14 A2,2 0 1 0 8,14 A2,2 0 1 0 4,14";
    internal const string SearchIcon = "M2,7 A5,5 0 1 0 12,7 A5,5 0 1 0 2,7 M11,11 L16,16";
    internal const string Pin = "M5,2 H13 L12,7 L15,11 H3 L6,7 Z M9,11 V16";
    internal const string Half = "M9,2 A7,7 0 1 1 9,16 A7,7 0 1 1 9,2 M9,2 V16 A7,7 0 0 1 9,2";
    internal const string RefreshIcon = "M15,7 A6,6 0 1 0 15,11 M15,2 V7 H10";
    internal const string Eye = "M1,9 Q9,0 17,9 Q9,18 1,9 Z M7,9 A2,2 0 1 0 11,9 A2,2 0 1 0 7,9";
    internal const string ClosedEye = "M1,6 Q9,15 17,6 M4,9 L2,11 M7,11 L6,13 M11,11 L12,13 M14,9 L16,11";
}

internal class PanelWindow : Window
{
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y,
        int cx, int cy, uint flags);

    internal PanelWindow()
    {
        Title = "一眼 · Peek";
        FontFamily = new("Segoe UI, Microsoft YaHei UI, Microsoft YaHei");
        FontSize = 13;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        SizeToContent = SizeToContent.WidthAndHeight;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        Topmost = true;
        UseLayoutRounding = true;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        SizeChanged += (_, _) => Dispatcher.InvokeAsync(KeepVisible, DispatcherPriority.Loaded);
        MouseLeftButtonDown += (_, e) => {
            if (e.LeftButton == MouseButtonState.Pressed && e.ClickCount == 1) DragMove();
        };
    }

    internal void KeepVisible()
    {
        if (!IsVisible) return;
        var hwnd = new WindowInteropHelper(this).Handle;
        var area = Forms.Screen.FromHandle(hwnd).WorkingArea;
        var origin = PointToScreen(new Point(0,0));
        var dpi = VisualTreeHelper.GetDpi(this);
        int x = Math.Clamp((int)origin.X, area.Left, Math.Max(area.Left, area.Right - (int)Math.Ceiling(ActualWidth * dpi.DpiScaleX)));
        int y = Math.Clamp((int)origin.Y, area.Top, Math.Max(area.Top, area.Bottom - (int)Math.Ceiling(ActualHeight * dpi.DpiScaleY)));
        if (x != (int)origin.X || y != (int)origin.Y) SetWindowPos(hwnd, IntPtr.Zero, x, y, 0, 0, 0x15);
    }
}
