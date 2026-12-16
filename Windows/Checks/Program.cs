using Peek;
using System.Text;
using System.Text.Json;
using System.Globalization;
using static Peek.Market;

CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("de-DE"); // Host locale must not affect prices.
int count = 0;
void Check(bool ok, string description)
{
    if (!ok) throw new Exception("检查失败：" + description);
    count++;
}
void Reject(Action action, string description)
{
    try { action(); }
    catch (Exception ex) when (ex is InvalidDataException or JsonException or InvalidOperationException)
    {
        count++;
        return;
    }
    throw new Exception("应拒绝：" + description);
}
var now = new DateTime(2026,12,14,10,30,0);
var fund = Security.Parse("588260")!;
var bank = Security.Parse("sz000001")!;
Check(bank.Id == "000001.SZ" && bank.Symbol == "sz000001", "证券标识");
Check(fund == Security.Parse("sh.588260") && fund.Digits == 3, "ETF");
Check(Security.Parse("920001")?.Exchange == "BJ" && Security.Parse("159915")?.Fund == true, "北交所及深市 ETF");
Check(Security.Parse("000001.SH") == null && Security.Parse("60051") == null &&
      Security.Parse("999999") == null && Security.Parse("基金588260") == null, "无效代码");
Check(!TradingDate(new(2026,10,1)) && !TradingDate(now.AddDays(-2)), "休市");
Check(Next(now,false) == now.AddSeconds(5) && Next(now,true) == now.AddSeconds(5), "盘中轮询");
var lunch = now.Date.AddHours(12);
Check(Next(lunch,false) == lunch.AddMinutes(5) && Next(lunch,true) == lunch.AddSeconds(30), "午间轮询");
Check(Next(lunch.AddMinutes(59),false) == lunch.AddHours(1), "午后开市");
Check(Number("1,2") == null && Number("1e4") == null && Number("-1") == null && Show(-2.005m) == "-2.01", "数字格式");
var input = new Settings("2026-12-11 1.950 1000 5.00\n2026-12-14 1.960 500","2.5","5");
var all = input.Parse(fund,now);
Check(all.Shares == 1500 && all.Cost == 2940 && all.Average == 1.96m, "持仓成本");
Check(all.Fees.Charge(0) == 0 && all.Fees.Charge(10) == 5 && all.Fees.Charge(40020) == 10.01m, "四舍五入");
var sh = """{"code":"588260","snap":["588260","科创技术",20261214,103000,2.019,2.030,2.031,1.964,1.984,4388500,8705632,-0.035,-1.73,2.423,1.615,[1.983,600,1.982,400,0,0,0,0,0,0]]}""";
var q = Quotes.Parse(fund,Encoding.UTF8.GetBytes(sh),false);
Check(q.Name == "科创信息ETF华安" && q.Upper == 2.423m && q.Lower == 1.615m, "沪市行情");
Check(q.Live(now) && q.Live(now.AddSeconds(15)) && !q.Live(now.AddSeconds(16)), "过期报价");
Check(!q.Usable(now.AddSeconds(-4)) && !q.Usable(now,q with { Time = now.AddSeconds(1) }), "未来和回退报价");
Check(Status(q,false,now.AddSeconds(16)) == "行情过期" && Status(q,false,lunch) == "午休", "报价状态");
Check(q.Proceeds(1000) == 1982.60m && q.Proceeds(1001) == null, "买盘覆盖");
var sale = all.Evaluate(q,now)!;
Check(sale.Available == 1984 && sale.Locked == 992 && sale.Profit == 22.60m && sale.FromBook, "跨档净盈亏");
Check(all.Evaluate(q,lunch)?.Profit == 24, "非连续交易按最新价");
var unlocked = (input with { SameDay = true }).Parse(fund,now).Evaluate(q,now)!;
Check(unlocked.Locked == 0 && !unlocked.FromBook && unlocked.Profit == 31, "T+0");
Check(all.Evaluate(q with { Time = now.AddDays(-1) },now) == null, "报价早于买入日");
var actual = new Settings("20261211 1.9 1000 4\n20261214 1.8 500");
Check(actual.Parse(fund,now).Cost == 2809 && (actual with { Minimum = "6" }).Parse(fund,now).Cost == 2810, "实扣费用优先");
Check(actual.Parse(fund,now).Lots[0].Entry == "20261211 1.9 1000 4", "记录编辑");
Reject(() => new Settings("20261215 1 1").Parse(fund,now),"未来买入");
Reject(() => new Settings("20261212 1 1").Parse(fund,now),"周末");
Reject(() => new Settings("20261211 1 1 0.001").Parse(fund,now),"费用超过两位小数");
Reject(() => new Settings(Rate:"31").Parse(fund,now),"费率");
Reject(() => Quotes.Parse(Security.Parse("600519")!,Encoding.UTF8.GetBytes(sh),false),"错配行情");
Reject(() => Quotes.Parse(fund,Encoding.UTF8.GetBytes(sh.Replace("2.423","1.720")),false),"越界行情");
var sz = """{"code":"0","data":{"code":"000001","name":"平安银行","marketTime":"2026-12-14 10:30:00","now":"10.00","open":"10.00","sellbuy5":[{},{},{},{},{},{"price":"10.00","volume":10},{"price":"0","volume":0},{},{},{}]}}""";
var b = Quotes.Parse(bank,Encoding.UTF8.GetBytes(sz),false);
Check(b.Proceeds(1000) == 10000 && b.Proceeds(1001) == null && b.Upper == null,"深交所数量换算");
var stocks = new Settings("20261211 10 1000",SameDay:true).Parse(bank,now);
Check(!stocks.SameDay && stocks.Cost == 10005.10m && stocks.Evaluate(b,now)?.Profit == -15.20m, "股票费用及锁定");
string[] parts = new string[50];
parts[0] = "v_sz000001=\"51"; parts[1] = "平安银行"; parts[2] = "000001"; parts[3] = "10.00";
parts[30] = "20261214103000"; parts[47] = "11"; parts[48] = "9";
var t = Quotes.Parse(bank,Encoding.GetEncoding(54936).GetBytes(string.Join("~",parts)),true);
Check(t.Name == b.Name && t.Bids.Count == 0 && b.Supplement(t).Upper == 11, "腾讯 GB18030 与补充涨跌停");
Check(b.Supplement(q).Upper == null && b.Supplement(t with { Time = lunch.AddDays(-1) }).Upper == null, "拒绝异日或异代码补充");

var rule = Rule.Parse("1.984","1.90",fund);
Reject(() => Rule.Parse("1.234","",bank),"股票三位小数");
Reject(() => Rule.Parse("1","2",fund),"上下限倒置");
Check(rule.Check(bank,q,now).Hit == null && rule.Check(fund,q,now.AddSeconds(16)).Hit == null, "异代码和过期提醒");
Check(rule.Check(fund,q with { Time = lunch },lunch).Hit == null, "午休提醒");
var hit = rule.Check(fund,q,now);
Check(hit.Hit != null && hit.Remaining.Check(fund,q,now).Hit == null && hit.Remaining.Low == 1.9m, "上限只触发一次");
Check(hit.Remaining.Check(fund,q with { Last = 1.89m },now).Remaining == new Rule(), "独立下限");

var prefs = new Preferences().Select(q).Merge(new() { [fund.Id] = input }).Select(b);
Check(prefs.Current == bank.Id && prefs.Recent.Single() == fund.Id && !prefs.Holdings.ContainsKey(bank.Id),"按代码隔离");
var style = new Look(Layout.Line, Surface.Dark, 95, 60);
var small = prefs.ChangeLook(style).ToggleDiscreet();
Check(small.Look == Look.Discreet && small.ToggleDiscreet().Look == style, "低调模式往返");
Check(small.ChangeLook(new()).Previous == null,"恢复默认清除之前的低调模式");
var mac = """{"format":1,"holdings":{"000001.SZ":{"entries":"20261211 10 1000","minimum":"","rate":""}}}""";
var items = Storage.ReadBackup(Encoding.UTF8.GetBytes(mac),now);
Check(items[bank.Id].SameDay == null && prefs.Merge(items).Holdings.Count == 2,"Mac 备份合并");
Reject(() => Storage.ReadBackup(Encoding.UTF8.GetBytes(mac.Replace("000001.SZ","000001.SH")),now),"无效备份代码");
Reject(() => Storage.ReadBackup(Encoding.UTF8.GetBytes(mac.Replace("20261211","bad")),now),"无效备份记录");
Reject(() => Storage.ReadBackup(Encoding.UTF8.GetBytes(mac.Replace("entries","none")),now),"缺失备份字段");
Reject(() => Storage.ReadBackup(new byte[8*1024*1024+1],now),"过大备份");
var temp = Directory.CreateTempSubdirectory("peek-checks-");
try
{
    var store = new Storage(Path.Combine(temp.FullName,"prefs.json"));
    string path = Path.Combine(temp.FullName,"export.json");
    // Make the round trip independent of the computer's current date.
    var saved = prefs.Merge(new() { [fund.Id] = new Settings("20240105 1.23 100 0.45") }).SetRule(fund.Id,rule);
    store.Save(saved);
    var restored = store.Load();
    Check(restored.Alerts[fund.Id] == rule && restored.Holdings[fund.Id] == saved.Holdings[fund.Id],"本地持久化");
    store.Export(path,restored);
    Check(store.Import(path)[fund.Id] == saved.Holdings[fund.Id] && !File.ReadAllText(path).Contains("alerts"), "导出只含持仓与费率");
}
finally { temp.Delete(true); }

if (args.Contains("--online"))
{
    foreach (var target in new[]{ fund, bank, Security.Parse("920001")! })
    {
        try
        {
            var live = await Quotes.Fetch(target, null, CancellationToken.None);
            Console.WriteLine(target.Id + " " + (live == null ? "无有效报价" : $"{live.Source} · {live.Time:yyyy-MM-dd HH:mm:ss} · {live.Bids.Count} 档买盘"));
            if (live == null) Environment.ExitCode = 1;
        }
        catch (Exception ex) { Console.Error.WriteLine(ex.Message); Environment.ExitCode = 1; }
    }
}
foreach (string sample in args.Where(arg => arg != "--online"))
{
    var data = File.ReadAllBytes(sample);
    var target = Path.GetFileName(sample) == "qqsz.dat" ? bank : fund;
    Check(Quotes.Parse(target,data,true).Upper != null,"本地腾讯样本 " + sample);
}
Console.WriteLine($"通过 {count} 项检查。");
