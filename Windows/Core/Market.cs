using System.Globalization;
using System.Text.RegularExpressions;

namespace Peek;

public sealed record Security(string Code, string Exchange, bool Fund)
{
    public string Id => Code + "." + Exchange;
    public string Symbol => Exchange.ToLowerInvariant() + Code;
    public bool IsUS => Exchange == "US";
    public int Digits => Fund ? 3 : 2;
    public string Currency => IsUS ? "美元" : "元";
    public string CurrencySign => IsUS ? "$" : "¥";
    public decimal MaxPurchasePrice => IsUS ? 999999m : 10000m;
    public DateTime TradeDay(DateTime time) => IsUS ? USMarket.TradeDate(USMarket.Eastern(time)) : time.Date;
    public bool ValidDay(DateTime day) => IsUS ? USMarket.TradingDay(day) : Market.TradingDate(day);
    public string Unit => Fund ? "份" : "股";

    public static Security? Parse(string? raw)
    {
        string input = raw?.Trim().ToUpperInvariant() ?? "";
        string ticker = input.EndsWith(".US",StringComparison.Ordinal) ? input[..^3] : input;
        if (Regex.IsMatch(ticker, @"\A[A-Z]{1,5}(?:[.][A-Z])?\z")) return new(ticker,"US",false);
        string code = new(input.Where(char.IsAsciiDigit).ToArray());
        if (code.Length != 6) return null;
        var (market, fund) = code[..3] switch
        {
            "600" or "601" or "603" or "605" or "688" or "689" => ("SH", false),
            "000" or "001" or "002" or "003" or "300" or "301" or "302" => ("SZ", false),
            "920" => ("BJ", false),
            "159" => ("SZ", true),
            _ when code[..2] is "51" or "52" or "56" or "58" => ("SH", true),
            _ => ("", false)
        };
        if (market == "" || (input != code && input != market + code &&
            input != market + "." + code && input != code + "." + market)) return null;
        return new(code, market, fund);
    }
}

public static class Market
{
    // All timestamps, including those from providers, use the same Shanghai wall clock.
    public static DateTime Now => DateTime.SpecifyKind(DateTime.UtcNow.AddHours(8), DateTimeKind.Unspecified);
    static int Time(DateTime d) => d.Hour * 10000 + d.Minute * 100 + d.Second;
    public static bool TradingDate(DateTime d)
    {
        if (d.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday) return false;
        int mmdd = d.Month * 100 + d.Day;
        return d.Year != 2026 || mmdd is not (>= 101 and <= 103 or >= 215 and <= 223
            or >= 404 and <= 406 or >= 501 and <= 505 or >= 619 and <= 621
            or >= 925 and <= 927 or >= 1001 and <= 1007);
    }

    public static bool Session(DateTime d) => Time(d) is >= 93000 and < 113000 or >= 130000 and < 145700;
    public static bool Expected(DateTime d) => TradingDate(d) && Time(d) is >= 93000 and < 113010 or >= 130000 and < 150010;
    public static DateTime Next(DateTime now, bool failed)
    {
        var next = now.AddSeconds(Expected(now) ? 5 : failed ? 30 : Time(now) is > 150000 and < 150200 ? 15 : 300);
        if (TradingDate(now))
            foreach (var time in new[] { new TimeSpan(9,30,0), new TimeSpan(13,0,0), new TimeSpan(15,0,10) })
                if (now.Date + time > now && now.Date + time < next) next = now.Date + time;
        return next;
    }

    public static string Status(Quote? q, bool failed, DateTime now)
    {
        if (failed) return "连接异常";
        if (q == null) return "连接中";
        if (q.US != null) return USMarket.Status(q,now);
        if (Expected(now) && !q.Usable(now)) return "行情过期";
        if (q.Time.Date != now.Date) return "历史报价";
        if (q.Live(now)) return "交易中";
        return Time(now) switch {
            >= 113000 and < 130000 => "午休",
            >= 145700 and < 150000 => "收盘竞价",
            >= 150000 => "已收盘",
            _ => "非连续交易"
        };
    }

    public static decimal? Number(string? s) =>
        s is { Length: <= 16 } && Regex.IsMatch(s, @"\A[0-9]+(?:\.[0-9]{1,8})?\z") &&
        decimal.TryParse(s, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var n) ? n : null;
    public static decimal Cents(decimal value) => decimal.Round(value, 2, MidpointRounding.AwayFromZero);
    public static string Raw(decimal? n) => n?.ToString("0.########", CultureInfo.InvariantCulture) ?? "";
    public static string Show(decimal? n, int digits = 2, bool sign = false) => n is decimal value
        ? (sign && value > 0 ? "+" : "") + decimal.Round(value, digits, MidpointRounding.AwayFromZero)
            .ToString("N" + digits, CultureInfo.InvariantCulture) : "—";
}

public record Fees(decimal Rate, decimal Minimum, bool Stock)
{
    public decimal Charge(decimal amount, bool sale = false)
    {
        if (amount <= 0) return 0;
        decimal commission = Market.Cents(Math.Max(Minimum, amount * Rate / 10000m));
        if (!Stock) return commission;
        return commission + Market.Cents(amount / 100000m) + (sale ? Market.Cents(amount / 2000m) : 0);
    }
}

public record Lot(DateTime Date, decimal Price, long Quantity, decimal? ActualFee)
{
    public decimal Gross => Market.Cents(Price * Quantity);
    public string Entry => FormattableString.Invariant($"{Date:yyyyMMdd} {Market.Raw(Price)} {Quantity}") +
        (ActualFee.HasValue ? " " + Market.Raw(ActualFee) : "");

    public static Lot Read(string date, string price, string quantity, string? fee, DateTime now, Security security)
    {
        if (!DateTime.TryParseExact(date, new[] {"yyyyMMdd","yyyy-MM-dd"}, CultureInfo.InvariantCulture,
                DateTimeStyles.None, out var day) || day > security.TradeDay(now) || !security.ValidDay(day))
            throw new InvalidDataException("请选择实际成交的交易日。");
        if (Market.Number(price) is not decimal p || p <= 0 || p > security.MaxPurchasePrice ||
            !long.TryParse(quantity, NumberStyles.None, CultureInfo.InvariantCulture, out var qty) ||
            qty is <= 0 or > 1000000000 || Market.Cents(p * qty) <= 0)
            throw new InvalidDataException("请核对成交价和正整数数量。");
        decimal? paid = Market.Number(fee);
        if (!string.IsNullOrEmpty(fee) && (paid == null || Market.Cents(paid.Value) != paid))
            throw new InvalidDataException("实扣买入费请精确到分。");
        return new(day, p, qty, paid);
    }
}

// These four fields match the Swift Settings / LocalBackup format.
public record Settings(string Entries = "", string Rate = "", string Minimum = "", bool? SameDay = null)
{
    public Position Parse(Security security, DateTime now)
    {
        decimal? rate = Market.Number(Rate == "" ? "0" : Rate);
        decimal? min = Market.Number(Minimum == "" ? (security.IsUS ? "0" : "5") : Minimum);
        if (Entries == null || rate is null or > 30 || min is null or > 1000 || Market.Cents(min.Value) != min)
            throw new InvalidDataException("请核对万分比佣金（0–30）与单笔费用（0–1000，精确到分）。");
        var lots = new List<Lot>();
        using var lines = new StringReader(Entries);
        while (lines.ReadLine() is string line)
        {
            if (string.IsNullOrWhiteSpace(line)) continue;
            if (lots.Count >= 5000) throw new InvalidDataException("每个代码最多支持 5000 笔持仓。");
            string[] parts = Regex.Split(line.Trim(), @"[\s,，]+");
            if (parts.Length is < 3 or > 4) throw new InvalidDataException("买入记录格式有误。");
            lots.Add(Lot.Read(parts[0], parts[1], parts[2], parts.ElementAtOrDefault(3), now, security));
        }
        return new(lots, new(rate.Value, min.Value, !security.IsUS && !security.Fund), security.IsUS || security.Fund && SameDay == true);
    }
}

public record Estimate(decimal Available, decimal Locked, decimal? Profit, decimal? Percent, bool FromBook);
public record Position(IReadOnlyList<Lot> Lots, Fees Fees, bool SameDay)
{
    public long Shares => Lots.Sum(l => l.Quantity);
    decimal CostOf(Lot l) => l.Gross + (l.ActualFee ?? Fees.Charge(l.Gross));
    public decimal Cost => Lots.Sum(CostOf);
    public decimal? Average => Shares > 0 ? Cost / Shares : null;

    public Estimate? Evaluate(Quote? q, DateTime now)
    {
        if (q == null || Lots.Count == 0) return null;
        var day = q.TradeDay;
        if (Lots.Any(l => l.Date > day)) return null;
        var sellable = Lots.Where(l => SameDay || l.Date < day).ToArray();
        long qty = sellable.Sum(l => l.Quantity);
        decimal available = Market.Cents(q.Last * qty), locked = Market.Cents(q.Last * (Shares - qty));
        decimal? book = q.Live(now) ? q.Proceeds(qty) : null;
        decimal gross = book ?? available;
        if (qty == 0 || gross <= 0) return new(available, locked, null, null, false);
        decimal cost = sellable.Sum(CostOf);
        decimal profit = gross - Fees.Charge(gross, true) - cost;
        return new(available, locked, profit, profit * 100m / cost, book.HasValue);
    }
}

public record Rule(decimal? High = null, decimal? Low = null)
{
    public static Rule Parse(string high, string low, Security s)
    {
        decimal? Price(string raw)
        {
            raw = raw.Trim();
            if (raw == "") return null;
            if (Market.Number(raw) is not decimal p || p is <= 0 or >= 1000000 ||
                raw.Split('.').ElementAtOrDefault(1)?.Length > s.Digits)
                throw new InvalidDataException($"请输入正数，最多保留 {s.Digits} 位小数。");
            return p;
        }
        var rule = new Rule(Price(high), Price(low));
        if (rule.Low >= rule.High) throw new InvalidDataException("下限必须低于上限。");
        return rule;
    }

    public (Rule Remaining, string? Hit) Check(Security current, Quote q, DateTime now)
    {
        if (!current.IsUS && q.Security == current && q.Time.Date == now.Date && q.Usable(now) &&
            Market.Expected(now) && Market.Expected(q.Time))
        {
            if (q.Last >= High) return (this with { High = null }, "达到上限 " + Market.Show(High, current.Digits));
            if (q.Last <= Low) return (this with { Low = null }, "达到下限 " + Market.Show(Low, current.Digits));
        }
        return (this, null);
    }
}
