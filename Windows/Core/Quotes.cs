using System.Globalization;
using System.Text;
using System.Text.Json;
using static Peek.Market;

namespace Peek;

public record Quote(Security Security, string Name, DateTime Time, decimal Last,
                    decimal? Open, decimal? Upper, decimal? Lower, string Source,
                    IReadOnlyList<(decimal Price, long Quantity)> Bids, USPrice? US = null, decimal? PreviousClose = null)
{
    public int PriceDigits => Security.IsUS && Last < 1 ? 4 : Security.Digits;
    public string PriceText => (Security.IsUS ? "$" : "") + Show(Last,PriceDigits);
    public string TimestampText => Security.IsUS ? $"美东 {USMarket.Eastern(Time):MM-dd HH:mm:ss}" : $"{Time:MM-dd HH:mm:ss}";
    public DateTime TradeDay => Security.TradeDay(Time);
    public decimal? Reference => (Security.IsUS ? US?.Reference : PreviousClose) is decimal p and > 0 ? p : null;
    public decimal? Change => Last - Reference;
    public decimal? ChangePercent => Change * 100 / Reference;
    public bool Usable(DateTime now, Quote? previous = null) =>
        (previous == null || previous.Security != Security || Time >= previous.Time || USMarket.CanReturnToClose(this,previous,now)) &&
        (now - Time).TotalSeconds >= -3 && (Security.IsUS || !Expected(now) || (now - Time).TotalSeconds <= 15);

    public bool Live(DateTime now) => !Security.IsUS && TradingDate(now) && now.Date == Time.Date &&
        Session(now) && Session(Time) && Usable(now);

    public decimal? Proceeds(long shares)
    {
        if (shares <= 0) return null;
        decimal total = 0;
        foreach (var (price, quantity) in Bids)
        {
            long take = Math.Min(shares, quantity);
            total += price * take;
            shares -= take;
            if (shares == 0) return Cents(total);
        }
        return null;
    }

    public Quote Supplement(Quote? other)
    {
        if (other?.Security != Security || other.Time.Date != Time.Date ||
            other.Upper is not decimal hi || other.Lower is not decimal lo || Last < lo || Last > hi) return this;
        return this with { Upper = hi, Lower = lo, Bids = Bids.TakeWhile(b => b.Price >= lo && b.Price <= hi).ToArray() };
    }
}

public static class Quotes
{
    static readonly HttpClient Client = new() {
        Timeout = TimeSpan.FromSeconds(4), MaxResponseContentBufferSize = 4 * 1024 * 1024
    };
    static Quotes() => Encoding.RegisterProvider(CodePagesEncodingProvider.Instance);

    internal static string Decode(byte[] bytes)
    {
        try { return new UTF8Encoding(false, true).GetString(bytes); }
        catch (DecoderFallbackException) { return Encoding.GetEncoding(54936).GetString(bytes); }
    }

    public static Quote Parse(Security s, byte[] bytes, bool backup)
    {
        static InvalidDataException Invalid() => new("未取得有效报价，请核对代码或稍后重试。");
        static DateTime ReadTime(string text, string format = "yyyyMMddHHmmss") =>
            DateTime.TryParseExact(text, format, CultureInfo.InvariantCulture, DateTimeStyles.None, out var time)
                ? time : throw Invalid();
        string source, name;
        decimal? last, open, previousClose = null, high = null, low = null;
        DateTime time;
        var depth = new List<(decimal Price, long Quantity)>();
        if (backup)
        {
            string text = Decode(bytes);
            string[] a = text.Split('~');
            if (a.Length <= 48 || !a[0].StartsWith("v_" + s.Symbol + "=", StringComparison.Ordinal) || a[2] != s.Code)
                throw Invalid();
            source = "腾讯行情";
            name = a[1];
            time = ReadTime(a[30]);
            last = Number(a[3]);
            previousClose = Number(a[4]);
            open = Number(a[5]);
            high = Number(a[47]);
            low = Number(a[48]);
            // Tencent depth uses lots and is intentionally excluded from the sale estimate.
        }
        else
        {
            using var json = JsonDocument.Parse(bytes);
            var root = json.RootElement;
            if (s.Exchange == "SZ")
            {
                var data = root.GetProperty("data");
                if (root.GetProperty("code").ToString() != "0" || data.GetProperty("code").ToString() != s.Code) throw Invalid();
                source = "深交所";
                name = data.GetProperty("name").GetString() ?? "";
                time = ReadTime(data.GetProperty("marketTime").ToString(), "yyyy-MM-dd HH:mm:ss");
                last = Number(data.GetProperty("now").ToString());
                if (data.TryGetProperty("close",out var close)) previousClose = Number(close.ToString());
                open = Number(data.GetProperty("open").ToString());
                if (data.TryGetProperty("sellbuy5", out var book) && book.ValueKind == JsonValueKind.Array && book.GetArrayLength() == 10)
                    for (int i = 5; i < 10; i++)
                    {
                        if (Number(book[i].GetProperty("price").ToString()) is not decimal price ||
                            !long.TryParse(book[i].GetProperty("volume").ToString(), out long size) ||
                            size <= 0 || size > long.MaxValue / 100) break;
                        depth.Add((price, size * 100));
                    }
            }
            else
            {
                var a = root.GetProperty("snap");
                if (s.Exchange != "SH" || a.GetArrayLength() < 15 || root.GetProperty("code").ToString() != s.Code ||
                    a[0].ToString() != s.Code) throw Invalid();
                source = "上交所";
                name = a[1].GetString() ?? "";
                time = ReadTime(a[2].ToString() + a[3].ToString().PadLeft(6, '0'));
                last = Number(a[8].ToString());
                previousClose = Number(a[4].ToString());
                open = Number(a[5].ToString());
                high = Number(a[13].ToString());
                low = Number(a[14].ToString());
                if (a.GetArrayLength() > 15 && a[15].ValueKind == JsonValueKind.Array && a[15].GetArrayLength() == 10)
                    for (int i = 0; i < 10; i += 2)
                    {
                        if (Number(a[15][i].ToString()) is not decimal price ||
                            !long.TryParse(a[15][i+1].ToString(), out long size) || size <= 0) break;
                        depth.Add((price, size));
                    }
            }
        }
        name = name.Trim();
        if (name.Length is 0 or > 60 || last is null or <= 0 or >= 1000000) throw Invalid();
        if (s.Code == "588260" && name == "科创技术") name = "科创信息ETF华安";
        if (!(low > 0 && high > low)) high = low = null;
        if (last < low || last > high) throw Invalid();
        var bids = new List<(decimal, long)>();
        decimal cap = high ?? 1000000;
        foreach (var (price, quantity) in depth)
        {
            if (price <= 0 || price < low || price > cap) break;
            bids.Add((price, quantity));
            cap = price;
        }
        return new(s, name, time, last.Value, open > 0 ? open : null, high, low, source, bids, PreviousClose:previousClose);
    }

    static async Task<Quote?> Request(Security s, string url, bool backup, CancellationToken token)
    {
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            req.Headers.CacheControl = new() { NoCache = true };
            using var response = await Client.SendAsync(req, token).ConfigureAwait(false);
            if (response.StatusCode != System.Net.HttpStatusCode.OK) return null;
            return Parse(s, await response.Content.ReadAsByteArrayAsync(token).ConfigureAwait(false), backup);
        }
        catch (Exception e) when (!token.IsCancellationRequested && e is HttpRequestException or
            OperationCanceledException or JsonException or InvalidDataException or InvalidOperationException or
            KeyNotFoundException or FormatException or IOException) { return null; }
    }

    public static async Task<Quote?> Fetch(Security s, Quote? previous, CancellationToken token)
    {
        if (s.IsUS) return await USMarket.Fetch(s,previous,Client,token).ConfigureAwait(false);
        string? official = s.Exchange switch {
            "SH" => $"https://yunhq.sse.com.cn:32042/v1/sh1/snap/{s.Code}?select=code,name,date,time,prev_close,open,high,low,last,volume,amount,change,chg_rate,up_limit,down_limit,bid",
            "SZ" => "https://www.szse.cn/api/market/ssjjhq/getTimeData?marketId=1&code=" + s.Code,
            _ => null
        };
        string tencent = "https://qt.gtimg.cn/q=" + s.Symbol;
        Task<Quote?>? extra = null;
        if (official != null)
        {
            if (s.Exchange == "SZ" && (previous?.Upper == null || previous.Time.Date != Now.Date))
                extra = Request(s, tencent, true, token);
            var result = await Request(s, official, false, token);
            if (result != null && result.Usable(Now, previous))
            {
                if (result.Upper == null) result = result.Supplement(extra == null ? previous : await extra ?? previous);
                if (result.Usable(Now, previous)) return result;
            }
        }
        token.ThrowIfCancellationRequested();
        var fallback = await (extra ?? Request(s, tencent, true, token));
        return fallback?.Usable(Now, previous) == true ? fallback : null;
    }
}
