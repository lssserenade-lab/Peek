import Foundation
@main struct Checks {
    static func usChecks() throws {
        let s=Security(" aapl ")!
        precondition(s.isUS && s.id=="AAPL.US" && Security(s.id)==s)
        precondition(Security("brk.b.us")?.code=="BRK.B" && Security("QQQ")?.isUS==true)
        precondition(Security("AAPL,QQQ")==nil && Security("AAPL&x")==nil && Security("US.600519")==nil)
        func ny(_ text:String)->Date {USSession.timestamp.date(from:"2026-12-"+text)!}
        let pre=ny("18 05:00:40"), regular=ny("18 10:00:00"), post=ny("18 17:00:00")
        precondition(USSession.at(pre) == .pre && USSession.at(regular) == .regular && USSession.at(post) == .post)
        precondition(USSession.at(ny("18 21:00:00")) == .closed && USSession.at(ny("20 21:00:00")) == .night)
        precondition(USSession.at(ny("24 13:00:00")) == .post && USSession.at(ny("25 10:00:00")) == .closed)
        precondition(USSession.at(stamp.date(from:"20260706213000")!) == .regular)
        precondition(USSession.at(stamp.date(from:"20261218213000")!) == .pre)
        func sample(_ now:Date,_ close:String,_ extended:String,_ code:String="AAPL.OQ") throws ->Quote? {
            var a=Array(repeating:"",count:36)
            a[1]="Apple";a[2]=code;a[3]="100";a[4]="80";a[5]="90";a[30]="2026-12-"+close;a[35]="USD"
            let pan=["time":"2026-12-"+extended,"last":"103","tag":"after"]
            let stock:[String:Any]=["qt":[s.symbol:a],"pandata":pan]
            let bytes=try JSONSerialization.data(withJSONObject:["code":0,"data":[s.symbol:stock]])
            return USMarket.parse(bytes,security:s,sina:false,now:now)
        }
        let p=try sample(pre,"17 16:00:01","18 05:00:38")!
        precondition(p.usStatus(pre)=="盘前" && p.last==103 && p.changePercent==3 && p.priceText=="$103.00")
        precondition(p.usStatus(pre.addingTimeInterval(61))=="盘前·延迟")
        let r=try sample(regular,"18 10:00:00","18 05:00:38")!
        precondition(r.usStatus(regular)=="盘中" && r.last==100 && r.changePercent==25)
        let a=try sample(post,"18 16:00:01","18 16:59:58")!
        precondition(a.usStatus(post)=="盘后" && a.changePercent==3)
        precondition(p.open==nil && p.previousClose==100 && r.open==90 && r.previousClose==80)
        precondition(a.open==90 && a.previousClose==80 && a.reference==100)
        let (lots,fees)=try Settings(entries:"20261218 110 10").parse(now:pre,security:s)
        let position=Position(lots:lots,sameDay:true)
        precondition(fees.charge(1100,selling:true)==0 && position.cost==1100)
        precondition(position.amounts(at:p)?.available==1030 && position.amounts(at:p)?.locked==0)
        precondition(position.sale(gross:1030,fees:fees)?.profit == -70 && p.change == 3)
        let (paid,custom)=try Settings(entries:"20261217 110 10 1",minimum:"2").parse(now:pre,security:s)
        precondition(Position(lots:paid).sale(gross:1030,fees:custom)?.profit == -73)
        let close=try sample(post,"18 16:00:01","18 05:00:38")!
        precondition(close.usStatus(post)=="收盘价" && close.last==100 && !close.canReplace(a,at:post))
        precondition(close.canReplace(a,at:ny("18 20:01:00")))
        let n=try sample(ny("18 00:00:10"),"17 16:00:01","17 23:59:55")!
        precondition(n.us?.session == .night && n.changePercent==3 && n.open==nil && n.previousClose==100 && n.tradeDay==20261218)
        let invalid=try sample(pre,"17 16:00:01","18 05:00:38","MSFT.OQ")
        precondition(invalid==nil)
        let future=try sample(pre,"17 16:00:01","18 05:01:00")!
        precondition(future.us?.session == .closed)
        var fields=Array(repeating:"",count:38)
        fields[0]="Apple";fields[1]="100";fields[3]="2026-12-18 18:00:33";fields[5]="70";fields[21]="99"
        fields[24]="Dec 18 05:00AM EST";fields[25]="Dec 17 04:00PM EST";fields[26]="80";fields[37]="1797584398"
        let data=Data(("var hq_str_gb_aapl=\""+fields.joined(separator:",")+"\";").utf8)
        let fallback=USMarket.parse(data,security:s,sina:true,now:pre)!
        precondition(fallback.time==ny("18 05:00:33") && fallback.changePercent == -1 && fallback.previousClose==100 && fallback.open==nil)
        precondition(USMarket.parse(data,security:Security("QQQ")!,sina:true,now:pre)==nil)
        precondition(USSession.sinaTime("Dec 31 04:00PM EST",near:USSession.timestamp.date(from:"2027-01-02 00:00:00")!,detail:"")==ny("31 16:00:00"))
        print("通过美股代码、盘前盘后、常规和夜盘、夏令时、休市、跨年、延迟及双源解析检查")
    }
    static func main() throws {
        try usChecks()
        let now=stamp.date(from:"20261214103000")!
        let input=Settings(entries:"2026-12-11 1.950 1000 5.00\n2026-12-14 1.960 500",rate:"2.5",minimum:"5")
        let (lots,fees)=try input.parse(now:now)
        let all=Position(lots:lots), f=fees
        let eligible=all.eligible(on:day(now))
        precondition(all.shares==1500 && eligible.shares==1000 && eligible.cost==1955)
        precondition(all.eligible(on:20261215).shares==1500)
        precondition(all.eligible(on:20261211).shares==0)
        precondition(all.sale(gross:2976,fees:f)?.profit==31)
        precondition(f.charge(0)==0 && f.charge(10)==5 && f.charge(40020)==number("10.01"))
        let json=#"{"code":"588260","snap":["588260","科创技术",20261214,103000,2.019,2.030,2.031,1.964,1.984,4388500,8705632,-0.035,-1.73,2.423,1.615,[1.983,600,1.982,400,0,0,0,0,0,0]]}"#
        let q=try Quote.parse(Data(json.utf8),backup:false)
        precondition(q.change == Decimal(string:"-0.035") && q.previousClose==Decimal(string:"2.019"))
        let split=all.amounts(at:q)!
        precondition(split.available==1984 && split.locked==992)
        precondition(eligible.amounts(at:q)?.locked==0)
        precondition(Position(lots:[lots[1]]).amounts(at:q)?.available==0)
        precondition(Position(lots:[]).amounts(at:q)==nil)
        let future=Lot(date:20261215,shares:100,gross:200,buyFee:5,price:2,actualFee:nil)
        precondition(Position(lots:[future]).amounts(at:q)==nil)
        precondition(q.live(now) && !q.live(now.addingTimeInterval(16)))
        precondition(q.proceeds(1000)==number("1982.60") && q.proceeds(1001)==nil)
        let sold=eligible.sale(gross:q.proceeds(1000)!,fees:f)!
        precondition(sold.net==number("1977.60") && sold.profit==number("22.60"))
        precondition(eligible.sale(gross:1900,fees:f)?.profit == -60)
        precondition(!tradingDate(ymd.date(from:"20261001")!) && !tradingDate(ymd.date(from:"20261212")!))
        let pending=Settings(entries:"20261211 1.9 1000 4\n20261214 1.8 500")
        let partial=Position(lots:try pending.parse(now:now).0)
        precondition(partial.cost==2809 && partial.grossCost==2800)
        let added=try pending.changing(partial.lots,index:nil,entry:"20261214 1.980 100")
        let newLots=try added.parse(now:now).0
        precondition(newLots.count==3 && newLots[0].actualFee==4 && newLots[1].actualFee==nil)
        let edited=try added.changing(newLots,index:2,entry:"20261214 1.984 200")
        let revised=try edited.parse(now:now).0
        precondition(revised[2].gross==number("396.80"))
        var removed=try edited.changing(revised,index:2,entry:nil)
        removed.minimum="6"
        let finalLots=try removed.parse(now:now).0
        precondition(finalLots.count==2 && finalLots[0].buyFee==4 && finalLots[1].buyFee==6)
        precondition(partial.sale(gross:3000,fees:f)?.profit==186)
        let fallback=try pending.parse(now:now).1
        precondition(fallback.perTenThousand==nil && fallback.charge(50000)==5)
        precondition(partial.eligible(on:day(now)).sale(gross:2000,fees:fallback)?.profit==91)
        precondition((try? Settings(rate:"invalid").parse(now:now))==nil)
        var complete=pending
        complete.rate="2.5";complete.minimum="5"
        let confirmed=Position(lots:try complete.parse(now:now).0)
        precondition(confirmed.cost==2809 && confirmed.sale(gross:3000,fees:f)?.profit==186)
        precondition((try? Settings(entries:"20261215 1.9 1000 0").parse(now:now))==nil)
        precondition((try? Quote.parse(Data(json.replacingOccurrences(of:"588260",with:"123456").utf8),backup:false))==nil)
        if let data=try? Data(contentsOf:URL(fileURLWithPath:".build/qq.txt")) {
            let b=try Quote.parse(data,backup:true)
            precondition((b.lower ?? b.last)<b.last && (b.upper ?? b.last)>b.last && b.bids.isEmpty)
        }
        let bank=Security("000001")!, liquor=Security("sh600519")!
        precondition(bank == Security("000001.SZ") && bank.symbol=="sz000001")
        precondition(Security("000001.SH")==nil && Security("60051")==nil && Security("999999")==nil)
        precondition(Security("920001")?.exchange == .bj && Security("159915")?.digits==3)
        precondition(Security("sh588260")?.storageKey=="local588260" && liquor.storageKey != bank.storageKey)
        precondition(q.name=="科创信息ETF华安" && (try? Quote.parse(Data(json.utf8),backup:false,security:liquor))==nil)
        let sz=#"{"code":"0","data":{"code":"000001","name":"平安银行","marketTime":"2026-12-14 10:30:00","now":"12.34","open":"12.00"}}"#
        var quote=try Quote.parse(Data(sz.utf8),backup:false,security:bank)
        precondition(quote.name=="平安银行" && quote.upper==nil && quote.last==number("12.34"))
        precondition((try? Quote.parse(Data(sz.utf8),backup:false,security:Security("000002")!))==nil)
        let limits=Quote(security:bank,name:quote.name,time:now,last:12,open:12,upper:13,lower:11,bids:[],source:"test")
        quote.supplement(from:q)
        precondition(quote.upper==nil)
        quote.supplement(from:limits)
        precondition(quote.upper==13 && quote.lower==11)
        if let data=try? Data(contentsOf:URL(fileURLWithPath:".build/qqsz.dat")) {
            let b=try Quote.parse(data,backup:true,security:bank)
            precondition(b.name=="平安银行" && b.upper != nil)
        }
        let stock=try Settings(entries:"20261214 10 1000").parse(now:now,security:bank)
        let stocks=Position(lots:stock.0)
        precondition(stocks.cost==number("10005.10") && stocks.sale(gross:10000,fees:stock.1)?.profit==Decimal(string:"-15.20"))
        precondition(Position(lots:lots,sameDay:true).eligible(on:day(now)).shares==1500)
        let oldData=Data(#"{"entries":"20261211 1.9 1000","rate":"","minimum":""}"#.utf8)
        let old=try JSONDecoder().decode(Settings.self,from:oldData)
        precondition(old.sameDay==nil && old.entries.hasSuffix("1000"))
        print("通过：代码和市场、行情与涨跌停、持仓兼容、锁定、计费、净盈亏、跨档卖出及异常处理")
    }
}
