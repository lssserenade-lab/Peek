import Foundation
import CoreFoundation

struct Security: Hashable, Identifiable {
    enum Exchange: String { case sh="SH", sz="SZ", bj="BJ", us="US" }
    let code:String
    let exchange:Exchange
    let isFund:Bool
    var isUS:Bool {exchange == .us}
    var digits:Int {isFund ? 3:2}
    var unit:String {isFund ? "份":"股"}
    var id:String {code+"."+exchange.rawValue}
    var symbol:String {exchange.rawValue.lowercased()+code}
    var storageKey:String {self == .original ? "local588260":"position."+id}
    static let original=Security("588260")!
    init?(_ raw:String) {
        let s=raw.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        let ticker=s.hasSuffix(".US") ? String(s.dropLast(3)):s
        if ticker.range(of:#"^[A-Z]{1,5}(?:[.][A-Z])?$"#,options:.regularExpression) != nil {
            code=ticker;exchange = .us;isFund=false
            return
        }
        let c=String(s.filter { $0.isASCII && $0.isNumber })
        guard c.count==6 else {return nil}
        code=c
        switch String(c.prefix(3)) {
        case "600","601","603","605","688","689": exchange = .sh; isFund=false
        case "000","001","002","003","300","301","302": exchange = .sz; isFund=false
        case "920": exchange = .bj; isFund=false
        case "159": exchange = .sz; isFund=true
        default:
            guard ["51","52","56","58"].contains(String(c.prefix(2))) else {return nil}
            exchange = .sh; isFund=true
        }
        let e=exchange.rawValue
        guard [c,e+c,c+"."+e,e+"."+c].contains(s) else {return nil}
    }
    var official:URL? {
        switch exchange {
        case .sh: return URL(string:"https://yunhq.sse.com.cn:32042/v1/sh1/snap/\(code)?select=code,name,date,time,prev_close,open,high,low,last,volume,amount,change,chg_rate,up_limit,down_limit,bid")
        case .sz: return URL(string:"https://www.szse.cn/api/market/ssjjhq/getTimeData?marketId=1&code="+code)
        case .bj,.us: return nil
        }
    }
    var tencent:URL {URL(string:"https://qt.gtimg.cn/q="+symbol)!}
    func name(_ raw:String) -> String {
        if self == .original && raw=="科创技术" { return "科创信息ETF华安" }
        return raw
    }
}
private let szClock=fmt("yyyy-MM-dd HH:mm:ss")
private struct Shenzhen:Decodable {
    let code:String
    let data:Snapshot
    struct Snapshot:Decodable {
        let code,name,marketTime,now,open:String
        let close:String?
        let sellbuy5:[Level]?
    }
    struct Level:Decodable {let price:String;let volume:Int}
}
struct Quote {
    let security:Security, name:String, time:Date, last:Decimal
    let open:Decimal?
    var upper:Decimal?,lower:Decimal?
    let bids:[(Decimal,Int)], source:String
    var us:USPrice? = nil
    var previousClose:Decimal? = nil
    var tradeDay:Int {security.tradeDay(time)}
    var reference:Decimal? {(security.isUS ? us?.reference:previousClose).flatMap{$0>0 ? $0:nil}}
    var change:Decimal? {reference.map{last-$0}}
    var changePercent:Decimal? {reference.map{(last-$0)*100/$0}}
    func live(_ now:Date) -> Bool {
        guard !security.isUS else {return false}
        let age=now.timeIntervalSince(time)
        return tradingDate(now) && day(now)==day(time) && session(now) && session(time) && age >= -3 && age<=15
    }
    func proceeds(_ shares:Int) -> Decimal? {
        var left=shares, total:Decimal=0
        guard left>0 else {return nil}
        for (price,qty) in bids {
            let take=min(left,qty)
            total+=price*Decimal(take)
            left-=take
            if left==0 {return cents(total)}
        }
        return nil
    }
    mutating func supplement(from other:Quote) {
        guard other.security==security, day(other.time)==day(time),
              let hi=other.upper, let lo=other.lower, (lo...hi).contains(last) else {return}
        upper=hi;lower=lo
    }
    static func parse(_ data:Data,backup:Bool,security s:Security = .original) throws -> Quote {
        let invalid=Problem("未取得有效报价，请核对代码或稍后重试")
        var name:String, time:Date, last:Decimal, prior:Decimal?, open:Decimal?, hi:Decimal?, lo:Decimal?
        var depth:[(Decimal,Int)]=[]
        let source:String
        if backup {
            let gb=String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
            guard let text=String(data:data,encoding:.utf8) ?? String(data:data,encoding:gb) else {throw invalid}
            let a=text.components(separatedBy:"~")
            guard a.count>48,a[0].hasPrefix("v_"+s.symbol+"="),a[2]==s.code,
                  let t=stamp.date(from:a[30]),stamp.string(from:t)==a[30],
                  let p=number(a[3]) else {throw invalid}
            source="腾讯行情";time=t;last=p;name=a[1];prior=number(a[4]);open=number(a[5])
            hi=number(a[47]);lo=number(a[48])
            // Tencent depth is in lots. Don't use it for an immediate sale estimate.
        } else if s.exchange == .sz {
            let r=try JSONDecoder().decode(Shenzhen.self,from:data)
            let d=r.data
            guard r.code=="0",d.code==s.code,let t=szClock.date(from:d.marketTime),
                  let p=number(d.now) else {throw invalid}
            source="深交所";name=d.name;time=t;last=p;prior=d.close.flatMap(number);open=number(d.open)
            if let book=d.sellbuy5,book.count==10 {
                for row in book.suffix(5) {
                    guard let price=number(row.price), row.volume>0, row.volume<=Int.max/100 else {break}
                    depth.append((price,row.volume*100))
                }
            }
        } else {
            guard s.exchange == .sh,
                  let obj=try JSONSerialization.jsonObject(with:data) as? [String:Any],
                  obj["code"] as? String==s.code,let a=obj["snap"] as? [Any],a.count>=15,
                  a[0] as? String==s.code,let title=a[1] as? String,
                  let d=a[2] as? Int,let ticks=a[3] as? Int, (0...235959).contains(ticks),
                  let t=stamp.date(from:String(format:"%08d%06d",d,ticks)),day(t)==d,moment(t)==ticks,
                  let p=number(String(describing:a[8])) else {throw invalid}
            time=t; last=p;name=title;source="上交所"
            prior=number(String(describing:a[4]))
            open=number(String(describing:a[5]))
            hi=number(String(describing:a[13]));lo=number(String(describing:a[14]))
            if a.count>15,let book=a[15] as? [Any],book.count==10 {
                for i in stride(from:0,to:10,by:2) {
                    guard let price=number(String(describing:book[i])),let qty=book[i+1] as? Int,qty>0 else {break}
                    depth.append((price,qty))
                }
            }
        }
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty,title.count<=60,last>0,last<1000000 else {throw invalid}
        if let h=hi,let l=lo,l>0,h>l {
            guard (l...h).contains(last) else {throw invalid}
        } else {hi=nil;lo=nil}
        var bids:[(Decimal,Int)]=[]
        for (p,n) in depth {
            guard p>0,p >= (lo ?? 0),p <= (bids.last?.0 ?? hi ?? 1000000) else {break}
            bids.append((p,n))
        }
        return Quote(security:s,name:s.name(title),time:time,last:last,open:open.flatMap{$0>0 ? $0:nil},
                     upper:hi,lower:lo,bids:bids,source:source,previousClose:prior)
    }
}
@MainActor enum Quotes {
    nonisolated static func expecting(_ now:Date) -> Bool {
        let t=moment(now)
        return tradingDate(now) && ((93000..<113010).contains(t) || (130000..<150010).contains(t))
    }
    static func request(_ s:Security,_ url:URL,backup:Bool) async throws -> Quote {
        let req=URLRequest(url:url,cachePolicy:.reloadIgnoringLocalAndRemoteCacheData,timeoutInterval:4)
        let (data,response)=try await URLSession.shared.data(for:req)
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode==200 else {throw URLError(.badServerResponse)}
        return try Quote.parse(data,backup:backup,security:s)
    }
    static func fetch(_ s:Security, previous:Quote?=nil) async throws -> Quote {
        let old=previous?.security==s ? previous:nil
        if s.isUS {return try await USMarket.fetch(s,previous:old)}
        let earliest=old?.time ?? .distantPast
        func usable(_ q:Quote) -> Bool {
            let now=Date(), age=now.timeIntervalSince(q.time)
            return q.time>=earliest && age >= -3 && (!expecting(now) || age<=15)
        }
        if let url=s.official {
            // Shenzhen snapshots omit limits. Obtain them once per trading day.
            let need=s.exchange == .sz && (old?.upper==nil || old.map{day($0.time)} != day(Date()))
            async let extra:Quote? = need ? (try? request(s,s.tencent,backup:true)) : nil
            if var result=try? await request(s,url,backup:false), usable(result) {
                if result.upper==nil,let limits=await extra ?? old {result.supplement(from:limits)}
                try Task.checkCancellation()
                if usable(result) {return result}
            }
            try Task.checkCancellation()
            if need,let backup=await extra,usable(backup) {return backup}
            if need {throw Problem("暂无有效报价，请核对代码或稍后重试")}
        }
        try Task.checkCancellation()
        let result=try await request(s,s.tencent,backup:true)
        guard usable(result) else {throw Problem("行情延迟，请稍后重试")}
        return result
    }
}
