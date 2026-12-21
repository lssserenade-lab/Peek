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
    saved = saved.Merge(new() { ["AAPL.US"] = new Settings("20240105 110 10") }) with { ShowMarketChange = true };
    store.Save(saved);
    var restored = store.Load();
    Check(restored.Alerts[fund.Id] == rule && restored.Holdings[fund.Id] == saved.Holdings[fund.Id],"本地持久化");
    Check(restored.ShowMarketChange && restored.Holdings["AAPL.US"].Entries=="20240105 110 10","美股持仓和行情开关持久化");
    store.Export(path,restored);
    Check(store.Import(path).ContainsKey("AAPL.US"),"美股备份往返");
    Check(store.Import(path)[fund.Id] == saved.Holdings[fund.Id] && !File.ReadAllText(path).Contains("alerts"), "导出只含持仓与费率");
}
finally { temp.Delete(true); }

var apple = Security.Parse(" aapl ")!;
Check(apple.IsUS && apple.Id == "AAPL.US" && Security.Parse(apple.Id) == apple && Security.Parse("BRK.B.US")?.Code == "BRK.B","美股代码");
Check(Security.Parse("AAPL&x")==null && Security.Parse("AAPL,QQQ")==null && Security.Parse("US.600519")==null,"非法美股代码");
DateTime NY(int day, int hour, int minute=0, int second=0) => new DateTime(2026,12,day,hour,minute,second).AddHours(13);
var pre = NY(18,5,0,40);
var regular = NY(18,10);
var post = NY(18,17);
Check(USMarket.SessionAt(NY(18,21))==USSession.Closed && USMarket.SessionAt(NY(20,21))==USSession.Night, "周末夜盘");
Check(USMarket.SessionAt(NY(24,13))==USSession.Post && USMarket.SessionAt(NY(25,10))==USSession.Closed, "美股早收与休市");
Check(USMarket.SessionAt(new(2026,7,6,21,30,0))==USSession.Regular && USMarket.SessionAt(new(2026,12,18,21,30,0))==USSession.Pre,"夏令时");
Quote? USSample(DateTime instant, string close, string extended, string code="AAPL.OQ")
{
    var a = Enumerable.Repeat("",36).ToArray();
    a[1]="Apple"; a[2]=code; a[3]="100"; a[4]="80"; a[5]="90"; a[30]="2026-12-"+close; a[35]="USD";
    var stock = new { qt=new { usAAPL=a }, pandata=new { time="2026-12-"+extended,last="103",tag="after" } };
    return USMarket.Parse(apple,JsonSerializer.SerializeToUtf8Bytes(new { code=0, data=new { usAAPL=stock } }),false,instant);
}
var before = USSample(pre,"17 16:00:01","18 05:00:38")!;
Check(Status(before,false,pre)=="盘前" && before.Last==103 && before.ChangePercent==3 && before.PriceText=="$103.00","盘前价");
Check(Status(before,false,pre.AddSeconds(61))=="盘前·延迟","美股延迟");
var normal = USSample(regular,"18 10:00:00","18 05:00:38")!;
Check(Status(normal,false,regular)=="盘中" && normal.Last==100 && normal.ChangePercent==25,"常规时段基准");
var after = USSample(post,"18 16:00:01","18 16:59:58")!;
Check(Status(after,false,post)=="盘后" && after.ChangePercent==3,"盘后基准");
Check(before.PreviousClose==100 && before.Open==null && normal.PreviousClose==80 && normal.Open==90,"盘前隐藏昨日开盘价");
Check(after.Open==90 && after.PreviousClose==80 && after.Reference==100,"盘后涨跌基准和昨收分开");
Check(q.Change == -0.035m && q.PreviousClose == 2.019m, "沪市 ETF 涨跌额");
var usHolding = new Settings("20261218 110 10").Parse(apple,pre);
Check(usHolding.Cost==1100 && usHolding.Fees.Charge(1100,true)==0,"美股默认美元零费用");
var usSale = usHolding.Evaluate(before,pre)!;
Check(usSale.Profit == -70 && before.Change == 3 && usSale.Available == 1030 && usSale.Locked == 0, "股票涨跌和个人盈亏独立");
Check(new Settings("20261217 110 10 1",Minimum:"2").Parse(apple,pre).Evaluate(before,pre)?.Profit == -73, "买入费与卖出费");
Check(!new Preferences().ShowMarketChange && (new Preferences { ShowMarketChange = true }).Select(before).ShowMarketChange,"默认关闭，切换标的保留涨跌设置");
var closed = USSample(post,"18 16:00:01","18 05:00:38")!;
Check(Status(closed,false,post)=="收盘价" && closed.Last==100 && !closed.Usable(post,after) && closed.Usable(NY(18,20,1),after),"不以收盘冒充盘后");
Check(USSample(NY(18,0,0,10),"17 16:00:01","17 23:59:55")?.ChangePercent==3,"跨午夜");
Check(USSample(pre,"17 16:00:01","18 05:00:38","MSFT.OQ")==null,"拒绝错配标的");
Check(USSample(pre,"17 16:00:01","18 05:01:00")?.US?.Session==USSession.Closed,"拒绝未来盘前价");
var fields = new string[38];
fields[0]="苹果"; fields[1]="100"; fields[3]="2026-12-18 18:00:33"; fields[5]="70"; fields[21]="99";
fields[24]="Dec 18 05:00AM EST"; fields[25]="Dec 17 04:00PM EST"; fields[26]="80"; fields[37]="1797584398";
var sina = Encoding.GetEncoding(54936).GetBytes("var hq_str_gb_aapl=\""+string.Join(',',fields)+"\";");
var alt = USMarket.Parse(apple,sina,true,pre);
Check(alt?.Time==NY(18,5,0,33) && alt.ChangePercent == -1 && alt.Name=="苹果" && alt.PreviousClose==100 && alt.Open==null,"新浪盘前时间与编码");
Check(USMarket.Parse(Security.Parse("QQQ")!,sina,true,pre)==null,"新浪代码校验");
Check(new Preferences().Select(before).Select(q).Recent.First()=="AAPL.US","美股最近查看");


byte[] Release(string tag, bool preview = false, bool draft = false) =>
    JsonSerializer.SerializeToUtf8Bytes(new { tag_name = tag, prerelease = preview, draft });
Check(PeekUpdate.Newer(Release("v1.10.0"),"1.2.0") == "1.10.0","版本按数字排序");
Check(PeekUpdate.Newer(Release("v1.2.0"),"1.2.0") == null &&
      PeekUpdate.Newer(Release("v1.1.9"),"1.2.0") == null,"不重复更新或降级");
Check(PeekUpdate.Newer(Release("v2.0.0",true),"1.2.0") == null &&
      PeekUpdate.Newer(Release("v2.0.0",false,true),"1.2.0") == null,"忽略预发布与草稿");
foreach (var invalid in new[]{"1.2","1.2.3.4","1.2.03","1.2.3/other","1.2.3-beta","1.2.-3"})
    Reject(() => PeekUpdate.ParseVersion(invalid),"拒绝无效版本");
Check(JsonSerializer.Deserialize<Preferences>("{}")!.AutoCheckUpdates,"旧版默认检查更新");
Reject(() => PeekUpdate.Verify("{}"u8.ToArray(),"1.1.0"),"拒绝未签名清单");
if (args.Contains("--update-package"))
{
    var version = File.ReadAllText("ReleaseTools/version.txt").Trim();
    string folder = Path.Combine("发布",version);
    byte[] signed = File.ReadAllBytes(Path.Combine(folder,"Peek-Update.json"));
    var verified = PeekUpdate.Verify(signed,"1.1.0",version);
    Reject(() => PeekUpdate.Verify(signed,version),"同版本不可安装");
    Reject(() => PeekUpdate.Verify(signed,"1.1.0","9.0.0"),"版本绑定");
    var envelope = JsonSerializer.Deserialize<Dictionary<string,byte[]>>(signed)!;
    envelope["payload"][1] ^= 1;
    Reject(() => PeekUpdate.Verify(JsonSerializer.SerializeToUtf8Bytes(envelope),"1.1.0"),"拦截清单修改");
    var scratch = Directory.CreateTempSubdirectory("peek-update-test-");
    try
    {
        var content = File.ReadAllBytes(Path.Combine(folder,$"Peek-{version}-Windows-x64.zip"));
        var path = Path.Combine(scratch.FullName,"Peek.exe");
        verified.Extract(content,path);
        // The macOS implementation of FileVersionInfo does not read native PE resources.
        // Follow the RT_VERSION entry in the Windows executable's resource directory.
        using (var pe = new System.Reflection.PortableExecutable.PEReader(File.OpenRead(path)))
        {
            var resources = pe.GetSectionData(pe.PEHeaders.PEHeader!.ResourceTableDirectory.RelativeVirtualAddress);
            int Entry(int offset, int? key)
            {
                var r = resources.GetReader();
                r.Offset = offset + 12;
                int n = r.ReadUInt16() + r.ReadUInt16();
                for (int i=0;i<n;i++)
                {
                    int id = r.ReadInt32(), value = r.ReadInt32();
                    if (key == null || key == id) return value & int.MaxValue;
                }
                throw new InvalidDataException("缺少 Windows 版本信息");
            }
            var data = resources.GetReader();
            data.Offset = Entry(Entry(Entry(0,16),1),null);
            var info = pe.GetSectionData(data.ReadInt32()).GetReader();
            info.Offset = 40;
            Check(info.ReadUInt32() == 0xFEEF04BD,"Windows 版本资源");
            info.ReadUInt32();
            uint high = info.ReadUInt32(), low = info.ReadUInt32();
            Check($"{high >> 16}.{high & 65535}.{low >> 16}" == version,"Windows 版本与签名一致");
        }
        if (OperatingSystem.IsWindows())
        {
            var info = System.Diagnostics.FileVersionInfo.GetVersionInfo(path);
            Check($"{info.FileMajorPart}.{info.FileMinorPart}.{info.FileBuildPart}" == version,"Windows 系统版本信息");
        }
        content[32] ^= 1;
        Reject(() => verified.Extract(content,path+"bad"),"拦截安装包修改");
        File.AppendAllText(path,"x");
        Reject(() => verified.CheckExe(path),"拦截程序修改");
    }
    finally { scratch.Delete(true); }
    Console.WriteLine("通过已签名清单和 Windows 成品验证");
}
if (args.Contains("--update-online"))
    Console.WriteLine("GitHub 最新正式版查询成功，是否有更新：" +
        (await PeekUpdate.Check(File.ReadAllText("ReleaseTools/version.txt").Trim(), CancellationToken.None) != null));


if (args.Contains("--online"))
{
    foreach (var target in new[]{ fund, bank, Security.Parse("920001")!, apple, Security.Parse("QQQ")! })
    {
        try
        {
            var live = await Quotes.Fetch(target, null, CancellationToken.None);
            Console.WriteLine(target.Id + " " + (live == null ? "无有效报价" : $"{live.Source} · {live.TimestampText} · {live.PriceText} · {Status(live,false,Now)}"));
            if (live == null) Environment.ExitCode = 1;
        }
        catch (Exception ex) { Console.Error.WriteLine(ex.Message); Environment.ExitCode = 1; }
    }
}
foreach (string sample in args.Where(arg => arg is not ("--online" or "--update-package" or "--update-online")))
{
    var data = File.ReadAllBytes(sample);
    var target = Path.GetFileName(sample) == "qqsz.dat" ? bank : fund;
    Check(Quotes.Parse(target,data,true).Upper != null,"本地腾讯样本 " + sample);
}
Console.WriteLine($"通过 {count} 项检查。");
