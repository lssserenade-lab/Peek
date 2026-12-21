import Foundation
import AppKit

private final class TemporaryPreferences:UserDefaults {
    private var values=[String:Any]()
    override func string(forKey key:String)->String? {values[key] as? String}
    override func data(forKey key:String)->Data? {values[key] as? Data}
    override func stringArray(forKey key:String)->[String]? {values[key] as? [String]}
    override func set(_ value:Any?,forKey key:String){values[key]=value}
    override func dictionaryRepresentation()->[String:Any] {values}
}

@main struct ReleaseChecks {
    @MainActor static func main() throws {
        try checkUpdates()
        let s=Security.original
        let other=Security("000001")!
        let now=stamp.date(from:"20261214103000")!
        func quote(_ s:Security,_ last:Decimal,_ time:Date)->Quote {
            Quote(security:s,name:"测试",time:time,last:last,open:last,upper:nil,lower:nil,bids:[],source:"test")
        }
        let q=quote(s,2,now)
        var alert=try AlertRule(high:"2.000",low:"1.90",security:s)
        precondition((try? AlertRule(high:"1",low:"2",security:s))==nil)
        precondition((try? AlertRule(high:"1.111",low:"",security:other))==nil)
        precondition((try? AlertRule(high:"0",low:"",security:other))==nil)
        precondition(alert.check(q,for:other,now:now)==nil)
        precondition(alert.check(q,for:s,now:now.addingTimeInterval(16))==nil)
        precondition(alert.check(q,for:s,now:now.addingTimeInterval(-5))==nil)
        for t in ["20261214120000","20261212103000","20261214151000"] {
            let time=stamp.date(from:t)!
            precondition(alert.check(quote(s,2,time),for:s,now:time)==nil)
        }
        precondition(alert.check(q,for:s,now:now) != nil)
        precondition(alert.check(q,for:s,now:now)==nil)
        var saved=try JSONDecoder().decode(AlertRule.self,from:JSONEncoder().encode(alert))
        precondition(saved.check(quote(s,1.899,now),for:s,now:now) != nil && !saved.active)
        let defaults=TemporaryPreferences()
        let feed=Feed(defaults:defaults,automatic:false)
        precondition(feed.onboarding && feed.quote==nil && feed.recent.isEmpty && feed.lots.isEmpty)
        feed.tick()
        precondition(!feed.busy && defaults.dictionaryRepresentation().isEmpty)
        feed.select(quote(other,11,now))
        precondition(!feed.onboarding && feed.recent.isEmpty && feed.security==other)
        try feed.apply(Settings(entries:"20261210 10 100"))
        feed.select(q)
        precondition(feed.lots.isEmpty && feed.recent==[other])
        try feed.apply(Settings(entries:"20261210 2 300"))
        let archive=try LocalBackup.read(from:defaults)
        let changes=try archive.validated(now:now)
        precondition(changes.count==2)
        let clean=TemporaryPreferences()
        for (k,v) in changes {clean.set(v,forKey:k)}
        let migrated=Feed(defaults:clean,automatic:false)
        precondition(!migrated.onboarding && migrated.lots.first?.shares==300)
        migrated.select(quote(other,11,now))
        precondition(migrated.lots.first?.shares==100)
        let malformed=LocalBackup(format:1,holdings:[s.id:Settings(entries:"bad")])
        precondition((try? malformed.validated(now:now))==nil)
        let newUser=Feed(defaults:TemporaryPreferences(),automatic:false)
        newUser.select(q)
        precondition(!newUser.onboarding && newUser.security==s && newUser.lots.isEmpty)
        let apple=Security("AAPL")!
        migrated.select(quote(apple,100,now))
        let restarted=Feed(defaults:clean,automatic:false)
        precondition(restarted.security==apple && restarted.lots.isEmpty && restarted.recent.first==other)
        try restarted.apply(Settings(entries:"20261210 110 10"))
        let withUS=try LocalBackup.read(from:clean).validated(now:now)
        precondition(withUS[apple.storageKey] != nil && restarted.fees?.charge(1000,selling:true)==0)
        restarted.select(quote(other,11,now))
        precondition(restarted.lots.first?.shares==100 && restarted.recent.first==apple)
        let icon=NSImage(contentsOfFile:"一眼.app/Contents/Resources/Yiyan.icns")
        precondition(icon != nil && icon!.isValid)
        print("通过首次选股、旧版迁移、持仓隔离、备份往返、异常文件、提醒有效期和单次触发、应用图标读取")
    }
}
