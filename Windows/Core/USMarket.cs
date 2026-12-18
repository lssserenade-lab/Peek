using System.Globalization;
using System.Text.Json;
using static Peek.Market;

namespace Peek;

public enum USSession { Pre, Regular, Post, Night, Closed }

public record USPrice(USSession Session, decimal? Reference);

public static class USMarket
{
    // Market.Now and Quote.Time are Shanghai wall times. Only use Eastern time at the
    // provider, calendar and display boundaries, never the computer's local zone.
    static readonly TimeZoneInfo EasternZone = TimeZoneInfo.FindSystemTimeZoneById(
        OperatingSystem.IsWindows() ? "Eastern Standard Time" : "America/New_York");
    public static DateTime Eastern(DateTime time) =>
        TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(time.AddHours(-8), DateTimeKind.Utc), EasternZone);
    static DateTime Shanghai(DateTime time) =>
        DateTime.SpecifyKind(TimeZoneInfo.ConvertTimeToUtc(time, EasternZone).AddHours(8), DateTimeKind.Unspecified);

    // https://www.nyse.com/markets/hours-calendars
    internal static bool TradingDay(DateTime d) => d.DayOfWeek is not (DayOfWeek.Saturday or DayOfWeek.Sunday) &&
        Key(d) is not (20260101 or 20260119 or 20260216 or 20260403 or 20260525 or 20260619 or 20260703 or 20260907 or 20261126 or 20261225
                    or 20270101 or 20270118 or 20270215 or 20270326 or 20270531 or 20270618 or 20270705 or 20270906 or 20271125 or 20271224
                    or 20280117 or 20280221 or 20280414 or 20280529 or 20280619 or 20280704 or 20280904 or 20281123 or 20281225);
    static int Key(DateTime d) => d.Year * 10000 + d.Month * 100 + d.Day;
    static int CloseHour(DateTime d) => Key(d) is 20261127 or 20261224 or 20271126 or 20280703 or 20281124 ? 13 : 16;
    internal static DateTime TradeDate(DateTime d) => d.Hour >= 21 ? d.Date.AddDays(1) : d.Date;

    static DateTime PreviousTradingDay(DateTime d)
    {
        var date = TradeDate(d);
        do { date = date.AddDays(-1); } while (!TradingDay(date));
        return date;
    }

    public static bool CanReturnToClose(Quote next, Quote previous, DateTime now) =>
        next.US?.Session == USSession.Closed &&
        previous.US?.Session is USSession.Pre or USSession.Post or USSession.Night &&
        (SessionAt(now) != previous.US.Session || TradeDate(Eastern(now)) != TradeDate(Eastern(previous.Time)));

    public static USSession SessionAt(DateTime time)
    {
        var d = Eastern(time);
        if (!TradingDay(TradeDate(d))) return USSession.Closed;
        if (d.Hour is >= 21 or < 4) return USSession.Night;
        if (d.Hour < 9 || d.Hour == 9 && d.Minute < 30) return USSession.Pre;
        if (d.Hour < CloseHour(d)) return USSession.Regular;
        return d.Hour < CloseHour(d)+4 ? USSession.Post : USSession.Closed;
    }

    public static string Status(Quote q, DateTime now)
    {
        var phase = q.US!.Session;
        if (phase == USSession.Closed) return "收盘价";
        if (phase != SessionAt(now) || TradeDate(Eastern(q.Time)) != TradeDate(Eastern(now))) return "历史报价";
        string label = phase switch {
            USSession.Pre => "盘前", USSession.Regular => "盘中", USSession.Post => "盘后", _ => "夜盘"
        };
        return label + ((now-q.Time).TotalSeconds > 60 ? "·延迟" : "");
    }

    static decimal? Price(string? raw) => Number(raw) is decimal p and > 0 and < 1000000 ? p : null;
    static DateTime? ReadTime(string? raw) =>
        DateTime.TryParseExact(raw, "yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? d : null;

    // Field 37 can stay frozen at 03:59:59 even as pre-market trades arrive.
    static DateTime? SinaTime(string raw, DateTime now, string detail)
    {
        var parts = raw.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length != 4 || parts[3] is not ("EST" or "EDT")) return null;
        var year = Eastern(now).Year;
        for (int y = year; y >= year-1; y--)
        {
            if (!DateTime.TryParseExact($"{y} {parts[0]} {parts[1]} {parts[2]}", "yyyy MMM d hh:mmtt",
                    CultureInfo.InvariantCulture, DateTimeStyles.None, out var minute) ||
                Math.Abs((Eastern(now)-minute).TotalDays) >= 8) continue;
            if (ReadTime(detail) is DateTime stamp && (Eastern(stamp)-minute).TotalSeconds is >= 0 and < 60)
                return stamp;
            return Shanghai(minute);
        }
        return null;
    }

    record Snapshot(string Name, decimal Last, decimal? Prior, decimal? Open, DateTime Time, decimal? Extended, DateTime? ExtendedTime);

    static Snapshot? Tencent(Security s, byte[] bytes)
    {
        using var json = JsonDocument.Parse(bytes);
        var root = json.RootElement;
        if (root.GetProperty("code").GetInt32() != 0) return null;
        var stock = root.GetProperty("data").GetProperty(s.Symbol);
        var a = stock.GetProperty("qt").GetProperty(s.Symbol);
        if (a.GetArrayLength() <= 35 || a[2].GetString() is not string symbol ||
            symbol.LastIndexOf('.') <= 0 || symbol[..symbol.LastIndexOf('.')] != s.Code ||
            a[35].GetString() != "USD" || Price(a[3].GetString()) is not decimal last ||
            ReadTime(a[30].GetString()) is not DateTime time) return null;
        decimal? extended = null;
        DateTime? extendedTime = null;
        if (stock.TryGetProperty("pandata", out var pan) && pan.ValueKind == JsonValueKind.Object &&
            pan.TryGetProperty("last", out var value) && value.ValueKind == JsonValueKind.String &&
            pan.TryGetProperty("time", out var stamp) && stamp.ValueKind == JsonValueKind.String &&
            ReadTime(stamp.GetString()) is DateTime t)
        {
            extended = Price(value.GetString());
            extendedTime = Shanghai(t);
        }
        return new(a[1].GetString() ?? "",last,Price(a[4].GetString()),Price(a[5].GetString()),Shanghai(time),extended,extendedTime);
    }

    static string SinaCode(Security s) => "gb_" + s.Code.ToLowerInvariant().Replace('.','$');
    static Snapshot? Sina(Security s, byte[] bytes, DateTime now)
    {
        var prefix = "var hq_str_" + SinaCode(s) + "=\"";
        var text = Quotes.Decode(bytes);
        if (!text.StartsWith(prefix, StringComparison.Ordinal)) return null;
        var a = text[prefix.Length..].Split('"')[0].Split(',');
        if (a.Length <= 26 || Price(a[1]) is not decimal last || SinaTime(a[25],now,a[3]) is not DateTime time)
            return null;
        return new(a[0],last,Price(a[26]),Price(a[5]),time,Price(a[21]),SinaTime(a[24],now,a[3]));
    }

    public static Quote? Parse(Security s, byte[] bytes, bool sina, DateTime now)
    {
        Snapshot? r;
        try { r = sina ? Sina(s,bytes,now) : Tencent(s,bytes); }
        catch (Exception e) when (e is JsonException or InvalidOperationException or KeyNotFoundException
                                  or ArgumentException or FormatException) { return null; }
        if (!s.IsUS || r == null || r.Name.Length is 0 or > 80 || (now-r.Time).TotalSeconds is < -3 or > 691200)
            return null;
        var regular = Eastern(r.Time);
        if (!TradingDay(regular)) return null;
        // Some exchanges stamp the official close a few minutes after the bell.
        var phase = regular.Hour >= CloseHour(regular) ? USSession.Closed : USSession.Regular;
        if (phase != USSession.Closed && SessionAt(r.Time) != USSession.Regular) return null;
        var current = SessionAt(now);
        var time = r.Time;
        var last = r.Last;
        var reference = r.Prior;
        if (current is not (USSession.Regular or USSession.Closed) &&
            r.ExtendedTime is DateTime t && r.Extended is decimal p && t > r.Time &&
            (t-now).TotalSeconds <= 3 && SessionAt(t) == current && TradeDate(Eastern(t)) == TradeDate(Eastern(now)))
        {
            time = t;
            last = p;
            var baseDay = current == USSession.Post ? TradeDate(Eastern(t)) : PreviousTradingDay(Eastern(t));
            reference = phase == USSession.Closed && regular.Date == baseDay ? r.Last : null;
            phase = current;
        }
        // Keep yesterday's close separate from the after-hours change baseline.
        var today = Eastern(now);
        bool regularToday = regular.Date == TradeDate(today);
        decimal? prior = regularToday ? r.Prior :
            regular.Date == PreviousTradingDay(today) && regular.Hour >= CloseHour(regular) ? r.Last : null;
        return new(s,r.Name,time,last,regularToday ? r.Open : null,null,null,sina ? "新浪" : "腾讯",[],new(phase,reference),prior);
    }

    public static async Task<Quote?> Fetch(Security s, Quote? previous, HttpClient client, CancellationToken token)
    {
        var phase = SessionAt(Now);
        bool preferSina = phase == USSession.Regular;
        Quote? best = null;
        foreach (bool sina in new[] { preferSina, !preferSina })
        {
            token.ThrowIfCancellationRequested();
            var url = sina ? "https://hq.sinajs.cn/list=" + SinaCode(s)
                           : "https://web.ifzq.gtimg.cn/appstock/app/UsMinute/query?code=" + s.Symbol;
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Get,url);
                req.Headers.CacheControl = new() { NoCache = true };
                if (sina) req.Headers.Referrer = new("https://finance.sina.com.cn/");
                using var res = await client.SendAsync(req,token).ConfigureAwait(false);
                if (res.StatusCode != System.Net.HttpStatusCode.OK) continue;
                var bytes = await res.Content.ReadAsByteArrayAsync(token).ConfigureAwait(false);
                var q = Parse(s,bytes,sina,Now);
                if (q == null || !q.Usable(Now,previous) || q.Time <= best?.Time) continue;
                best = q;
                if (phase == USSession.Closed || q.US?.Session == phase && (Now-q.Time).TotalSeconds <= 15) break;
            }
            catch (Exception e) when (!token.IsCancellationRequested &&
                e is HttpRequestException or OperationCanceledException or IOException) { continue; }
        }
        return best;
    }
}
