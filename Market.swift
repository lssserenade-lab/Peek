import Foundation

let shanghai = TimeZone(identifier:"Asia/Shanghai")!
func fmt(_ format: String) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier:"en_US_POSIX")
    f.timeZone = shanghai
    f.dateFormat = format
    return f
}
let ymd = fmt("yyyyMMdd"), stamp = fmt("yyyyMMddHHmmss"), clock = fmt("MM-dd HH:mm:ss")
func day(_ d: Date) -> Int { Int(ymd.string(from:d))! }
func moment(_ d: Date) -> Int { Int(stamp.string(from:d).suffix(6))! }
func session(_ d: Date) -> Bool {
    let t = moment(d)
    return (93000..<113000).contains(t) || (130000..<145700).contains(t)
}
func tradingDate(_ d: Date) -> Bool {
    var cal = Calendar(identifier:.gregorian)
    cal.timeZone = shanghai
    if cal.isDateInWeekend(d) { return false }
    let n = day(d)
    // Other years rely on the actual trading date in the exchange snapshot.
    return ![20260101...20260103,20260215...20260223,20260404...20260406,20260501...20260505,20260619...20260621,20260925...20260927,20261001...20261007].contains{$0.contains(n)}
}
func cents(_ x: Decimal) -> Decimal {
    var input=x, output=Decimal()
    NSDecimalRound(&output,&input,2,.plain)
    return output
}
func number(_ s: String) -> Decimal? {
    guard s.count<=16, s.range(of:"^[0-9]+([.][0-9]{1,8})?$",options:.regularExpression) != nil else { return nil }
    return Decimal(string:s,locale:Locale(identifier:"en_US_POSIX"))
}
func show(_ n: Decimal, _ digits: Int = 2, signed: Bool = false) -> String {
    let f = NumberFormatter()
    f.locale=Locale(identifier:"en_US_POSIX")
    f.numberStyle = .decimal
    f.usesGroupingSeparator = true
    f.groupingSize = 3
    f.minimumFractionDigits=digits
    f.maximumFractionDigits=digits
    f.roundingMode = .halfUp
    return (signed && n>0 ? "+" : "") + (f.string(from:n as NSDecimalNumber) ?? "—")
}
struct Problem: LocalizedError {
    let text:String
    init(_ text:String){self.text=text}
    var errorDescription:String?{text}
}
extension Security {
    var currency:String {isUS ? "美元":"元"}
    var currencySign:String {isUS ? "$":"¥"}
    var maxPurchasePrice:Decimal {isUS ? 999999:10000}
    var dateFormat:DateFormatter {isUS ? USSession.dateOnly:ymd}
    func tradeDate(_ instant:Date)->Date {isUS ? USSession.tradeDate(instant):instant}
    func tradeDay(_ instant:Date)->Int {Int(dateFormat.string(from:tradeDate(instant)))!}
    func validDay(_ date:Date)->Bool {isUS ? USSession.tradingDay(date):tradingDate(date)}
}

struct Fees {
    // A missing rate means a flat estimate, never a confirmed broker rate.
    let perTenThousand:Decimal?, minimum:Decimal
    var stock=false
    func charge(_ gross:Decimal, selling:Bool=false) -> Decimal {
        guard gross>0 else {return 0}
        let commission=cents(max(minimum,gross*(perTenThousand ?? 0)/10000))
        guard stock else {return commission}
        let transfer=cents(gross/100000)
        let stampDuty:Decimal=selling ? cents(gross/2000):0
        return commission+transfer+stampDuty
    }
}
struct Lot {
    let date:Int, shares:Int, gross:Decimal, buyFee:Decimal?
    let price:Decimal
    let actualFee:Decimal?
    var entry:String {
        var line = "\(date) \(price) \(shares)"
        if let actualFee { line += " \(actualFee)" }
        return line
    }
}
struct Settings: Codable {
    var entries="", rate="", minimum=""
    var sameDay:Bool?
    // Keep the existing on-disk format. Only explicit fees belong in column four.
    func changing(_ lots:[Lot], index:Int?, entry:String?) throws -> Settings {
        var lines=lots.map(\.entry)
        if let index {
            guard lines.indices.contains(index) else {throw Problem("记录已变动，请重新打开。")}
            if let entry { lines[index]=entry } else { lines.remove(at:index) }
        } else if let entry {
            lines.append(entry)
        }
        var next=self
        next.entries=lines.joined(separator:"\n")
        return next
    }
    func parse(now:Date,security:Security = .original) throws -> ([Lot], Fees) {
        let r=number(rate)
        guard rate.isEmpty || (r != nil && r!<=30),
              let m=number(minimum.isEmpty ? (security.isUS ? "0":"5"):minimum), m<=1000, cents(m)==m else {
            throw Problem("请核对佣金费率和单笔费用，金额精确到分。")
        }
        let fees=Fees(perTenThousand:r,minimum:m,stock:!security.isUS && !security.isFund)
        let lines=entries.split(whereSeparator:{$0.isNewline})
        guard lines.count<=5000 else {throw Problem("最多支持 5000 笔持仓。")}
        let dates=security.dateFormat, today=security.tradeDay(now)
        var lots:[Lot]=[]
        for (i,line) in lines.enumerated() {
            let a=line.split(whereSeparator:{$0.isWhitespace || ",，".contains($0)}).map(String.init)
            if a.isEmpty {continue}
            let failure=Problem("第 \(i+1) 行请核对日期、成交价、剩余数量和买入费用。")
            let ds=a[0].replacingOccurrences(of:"-",with:"")
            guard (3...4).contains(a.count), ds.count==8,let date=dates.date(from:ds),dates.string(from:date)==ds,let key=Int(ds),key<=today,security.validDay(date),
                  let price=number(a[1]),price>0,price<=security.maxPurchasePrice,let qty=Int(a[2]),qty>0,qty<=1000000000 else { throw failure }
            let gross=cents(price*Decimal(qty))
            var actualFee:Decimal?
            if a.count==4 {
                guard let actual=number(a[3]),cents(actual)==actual else {throw failure}
                actualFee=actual
            }
            guard gross>0 else {throw failure}
            lots.append(Lot(date:key,shares:qty,gross:gross,buyFee:actualFee ?? fees.charge(gross),price:price,actualFee:actualFee))
        }
        return (lots,fees)
    }
}
struct ResultPNL {
    let gross: Decimal, cost: Decimal, fee: Decimal
    var net: Decimal { gross-fee }
    var profit: Decimal { net-cost }
    var percent: Decimal { profit*100/cost }
}
struct Position {
    let lots:[Lot]
    var sameDay=false
    var shares:Int { lots.reduce(0){$0+$1.shares} }
    var grossCost:Decimal { lots.reduce(0){$0+$1.gross} }
    var cost:Decimal? {
        guard lots.allSatisfy({$0.buyFee != nil}) else {return nil}
        return grossCost + lots.compactMap(\.buyFee).reduce(0,+)
    }
    func eligible(on date:Int) -> Position { Position(lots:lots.filter{$0.date<date || (sameDay && $0.date==date)}) }
    func amounts(at quote:Quote) -> (available:Decimal, locked:Decimal)? {
        let date = quote.tradeDay
        guard shares > 0, !lots.contains(where: { $0.date > date }) else { return nil }
        let unlocked = eligible(on:date).shares
        return (cents(quote.last * Decimal(unlocked)), cents(quote.last * Decimal(shares-unlocked)))
    }
    func sale(gross:Decimal,fees:Fees) -> ResultPNL? {
        guard shares>0, let cost, cost>0, gross>0 else {return nil}
        return ResultPNL(gross:cents(gross),cost:cost,fee:fees.charge(cents(gross),selling:true))
    }
}
