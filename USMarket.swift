import Foundation
import CoreFoundation

enum USSession:String {
    case pre="盘前", regular="盘中", post="盘后", night="夜盘", closed="休市"

    static let zone=TimeZone(identifier:"America/New_York")!
    static let calendar:Calendar = {
        var c=Calendar(identifier:.gregorian)
        c.timeZone=zone
        return c
    }()
    // NYSE hours and calendars, including 13:00 early closes.
    // https://www.nyse.com/markets/hours-calendars
    private static let holidays:Set<Int>=[
        20260101,20260119,20260216,20260403,20260525,20260619,20260703,20260907,20261126,20261225,
        20270101,20270118,20270215,20270326,20270531,20270618,20270705,20270906,20271125,20271224,
        20280117,20280221,20280414,20280529,20280619,20280704,20280904,20281123,20281225
    ]
    private static let halfDays:Set<Int>=[20261127,20261224,20271126,20280703,20281124]
    private static func key(_ d:Date)->Int {
        let c=calendar.dateComponents([.year,.month,.day],from:d)
        return c.year!*10000+c.month!*100+c.day!
    }
    static func tradingDay(_ d:Date)->Bool {
        !calendar.isDateInWeekend(d) && !holidays.contains(key(d))
    }
    static func closeHour(_ d:Date)->Int {halfDays.contains(key(d)) ? 13:16}
    // Night session belongs to the following trading day, even across midnight.
    static func tradeDate(_ d:Date)->Date {
        let day=calendar.startOfDay(for:d)
        return calendar.component(.hour,from:d)>=21 ? calendar.date(byAdding:.day,value:1,to:day)! : day
    }
    static func previousTradingDay(_ d:Date)->Date {
        var day=tradeDate(d)
        repeat {day=calendar.date(byAdding:.day,value:-1,to:day)!} while !tradingDay(day)
        return day
    }
    static func at(_ d:Date)->USSession {
        let h=calendar.component(.hour,from:d)
        let date=tradeDate(d)
        guard tradingDay(date) else {return .closed}
        if h>=21 || h<4 {return .night}
        if h<9 || h==9 && calendar.component(.minute,from:d)<30 {return .pre}
        let close=closeHour(d)
        if h<close {return .regular}
        return h<close+4 ? .post:.closed
    }
    static func format(_ pattern:String)->DateFormatter {
        let f=fmt(pattern)
        f.timeZone=zone
        return f
    }
    static let timestamp=format("yyyy-MM-dd HH:mm:ss")
    static let dateOnly=format("yyyyMMdd")
    static let display=format("MM-dd HH:mm:ss")
    private static let sinaMinute=format("yyyy MMM d hh:mma")
    // Sina omits the year. Its field 37 can remain frozen at the end of overnight trading.
    static func sinaTime(_ raw:String,near now:Date,detail:String)->Date? {
        let parts=raw.split(separator:" ")
        guard parts.count==4,["EST","EDT"].contains(parts[3]) else {return nil}
        let year=calendar.component(.year,from:now)
        for y in [year,year-1] {
            let text=String(y)+" "+parts.prefix(3).joined(separator:" ")
            guard let minute=sinaMinute.date(from:text),abs(now.timeIntervalSince(minute))<8*86400 else {continue}
            if let t=fmt("yyyy-MM-dd HH:mm:ss").date(from:detail),
               calendar.isDate(t,equalTo:minute,toGranularity:.minute) {return t}
            return minute
        }
        return nil
    }
}

struct USPrice {
    let session:USSession
    let reference:Decimal?
}

extension Quote {
    var priceDigits:Int {security.isUS && last<1 ? 4:security.digits}
    var priceText:String { (security.isUS ? "$":"")+show(last,priceDigits) }
    var timestampText:String {
        security.isUS ? "美东 "+USSession.display.string(from:time):clock.string(from:time)
    }
    func canReplace(_ old:Quote?,at now:Date)->Bool {
        guard let old,old.security==security,time<old.time else {return true}
        // The regular close predates the final extended trade. Only fall back to
        // that close after the extended session ends, never during it.
        guard us?.session == .closed,let phase=old.us?.session,
              [.pre,.post,.night].contains(phase) else {return false}
        return USSession.at(now) != phase || USSession.tradeDate(now) != USSession.tradeDate(old.time)
    }
    func usStatus(_ now:Date)->String {
        guard let info=us else {return "无报价"}
        if info.session == .closed {return "收盘价"}
        guard USSession.at(now)==info.session, USSession.tradeDate(now)==USSession.tradeDate(time) else {return "历史报价"}
        return info.session.rawValue+(now.timeIntervalSince(time)>60 ? "·延迟":"")
    }
}

enum USMarket {
    private static func price(_ raw:String)->Decimal? {
        guard let p=number(raw),p>0,p<1000000 else {return nil}
        return p
    }
    private struct Snapshot {
        let name:String, last:Decimal, prior:Decimal?, open:Decimal?, time:Date
        let extended:Decimal?, extendedTime:Date?
    }
    private static func tencent(_ data:Data,_ s:Security)->Snapshot? {
        guard let root=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              root["code"] as? Int==0,let values=root["data"] as? [String:Any],
              let stock=values[s.symbol] as? [String:Any],let qt=stock["qt"] as? [String:Any],
              let a=qt[s.symbol] as? [String],a.count>35,
              a[2].split(separator:".").dropLast().joined(separator:".")==s.code,
              a[35]=="USD",let last=price(a[3]),let time=USSession.timestamp.date(from:a[30]) else {return nil}
        let pan=stock["pandata"] as? [String:Any]
        return Snapshot(name:a[1],last:last,prior:price(a[4]),open:price(a[5]),time:time,
                        extended:(pan?["last"] as? String).flatMap(price),
                        extendedTime:(pan?["time"] as? String).flatMap(USSession.timestamp.date))
    }
    static func sinaCode(_ s:Security)->String {"gb_"+s.code.lowercased().replacingOccurrences(of:".",with:"$")}
    private static func sina(_ data:Data,_ s:Security,_ now:Date)->Snapshot? {
        let gb=String.Encoding(rawValue:CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let prefix="var hq_str_"+sinaCode(s)+"=\""
        guard let raw=String(data:data,encoding:.utf8) ?? String(data:data,encoding:gb),
              raw.hasPrefix(prefix) else {return nil}
        let a=String(raw.dropFirst(prefix.count).prefix(while:{$0 != "\""})).components(separatedBy:",")
        guard a.count>26,let last=price(a[1]),
              let time=USSession.sinaTime(a[25],near:now,detail:a[3]) else {return nil}
        return Snapshot(name:a[0],last:last,prior:price(a[26]),open:price(a[5]),time:time,extended:price(a[21]),
                        extendedTime:USSession.sinaTime(a[24],near:now,detail:a[3]))
    }
    static func parse(_ data:Data,security s:Security,sina useSina:Bool,now:Date)->Quote? {
        guard s.isUS,let r=useSina ? sina(data,s,now):tencent(data,s),
              !r.name.isEmpty,r.name.count<=80,(-3...691200).contains(now.timeIntervalSince(r.time)),
              USSession.tradingDay(r.time) else {return nil}
        let current=USSession.at(now)
        var time=r.time, last=r.last, reference=r.prior
        // A 16:00:01 snapshot is the regular close, never an after-hours trade.
        let hour=USSession.calendar.component(.hour,from:r.time)
        var session:USSession = hour>=USSession.closeHour(r.time) ? .closed:.regular
        guard session == .closed || USSession.at(r.time) == .regular else {return nil}
        if current != .regular && current != .closed,
           let t=r.extendedTime,let p=r.extended,t>r.time,t.timeIntervalSince(now)<=3,
           USSession.at(t)==current,USSession.tradeDate(t)==USSession.tradeDate(now) {
            let baseDay=current == .post ? USSession.tradeDate(t):USSession.previousTradingDay(t)
            reference=session == .closed && USSession.calendar.isDate(baseDay,inSameDayAs:r.time) ? r.last:nil
            time=t;last=p;session=current
        }
        // The daily fields describe the regular session. In premarket the provider
        // still reports the previous day's open. After hours, change is vs today's close.
        let regularToday=USSession.calendar.isDate(r.time,inSameDayAs:USSession.tradeDate(now))
        let previousDay=USSession.calendar.isDate(r.time,inSameDayAs:USSession.previousTradingDay(now))
        let prior=regularToday ? r.prior : (previousDay && hour>=USSession.closeHour(r.time) ? r.last:nil)
        return Quote(security:s,name:r.name,time:time,last:last,open:regularToday ? r.open:nil,
                     upper:nil,lower:nil,bids:[],source:useSina ? "新浪":"腾讯",
                     us:USPrice(session:session,reference:reference),previousClose:prior)
    }
    private static func request(_ s:Security,sina:Bool) async throws ->Quote? {
        let url=sina ? "https://hq.sinajs.cn/list="+sinaCode(s)
                     : "https://web.ifzq.gtimg.cn/appstock/app/UsMinute/query?code="+s.symbol
        guard let endpoint=URL(string:url) else {return nil}
        var req=URLRequest(url:endpoint,cachePolicy:.reloadIgnoringLocalAndRemoteCacheData,timeoutInterval:4)
        if sina {req.setValue("https://finance.sina.com.cn/",forHTTPHeaderField:"Referer")}
        let (data,response)=try await URLSession.shared.data(for:req)
        guard (response as? HTTPURLResponse)?.statusCode==200 else {return nil}
        return parse(data,security:s,sina:sina,now:Date())
    }
    static func fetch(_ s:Security,previous:Quote?) async throws ->Quote {
        let session=USSession.at(Date())
        let preferSina=session == .regular
        var best:Quote?
        for sina in [preferSina,!preferSina] {
            try Task.checkCancellation()
            guard let q=try? await request(s,sina:sina),
                  q.canReplace(previous,at:Date()),q.time > (best?.time ?? .distantPast) else {continue}
            best=q
            if session == .closed || (q.us?.session==session && Date().timeIntervalSince(q.time)<=15) {break}
        }
        try Task.checkCancellation()
        guard let best else {throw Problem("暂无美股报价，请核对代码或稍后重试")}
        return best
    }
}
