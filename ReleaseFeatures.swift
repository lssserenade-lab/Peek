import Foundation
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import UserNotifications
import UniformTypeIdentifiers

// Register only one system key combination. No event tap or input monitoring.
private let keySignature:UInt32=0x5959494e
private let keyHandler:EventHandlerUPP = { _,event,context in
    guard let event,let context else {return OSStatus(eventNotHandledErr)}
    var id=EventHotKeyID()
    let status=GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                 nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
    guard status==noErr,id.signature==keySignature,id.id==1 else {return OSStatus(eventNotHandledErr)}
    let key=Unmanaged<VisibilityShortcut>.fromOpaque(context).takeUnretainedValue()
    Task { @MainActor in key.action?() }
    return noErr
}
@MainActor final class VisibilityShortcut {
    private var handler:EventHandlerRef?
    private var key:EventHotKeyRef?
    var action:(()->Void)?
    var registered:Bool {key != nil}
    func enable()->Bool {
        if registered {return true}
        if handler==nil {
            var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
            guard InstallEventHandler(GetApplicationEventTarget(),keyHandler,1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)==noErr else {return false}
        }
        let id=EventHotKeyID(signature:keySignature,id:1)
        return RegisterEventHotKey(UInt32(kVK_ANSI_G),UInt32(controlKey|optionKey|cmdKey),id,GetApplicationEventTarget(),0,&key)==noErr
    }
    func disable(){
        if let key {UnregisterEventHotKey(key);self.key=nil}
        if let handler {RemoveEventHandler(handler);self.handler=nil}
    }
}

struct AlertRule:Codable,Equatable {
    var high:Decimal?
    var low:Decimal?
    var active:Bool {high != nil || low != nil}
    init(high:String,low:String,security:Security) throws {
        func price(_ raw:String)throws -> Decimal? {
            let str=raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if str.isEmpty {return nil}
            guard let p=number(str),p>0,p<1000000,
                  (str.split(separator:".").dropFirst().first?.count ?? 0)<=security.digits else {
                throw Problem("请输入正数，最多保留 \(security.digits) 位小数。")
            }
            return p
        }
        self.high=try price(high)
        self.low=try price(low)
        if let h=self.high,let l=self.low,l>=h {throw Problem("下限必须低于上限。")}
    }
    // One notification per armed side. A new threshold must be saved to rearm it.
    mutating func check(_ q:Quote,for security:Security,now:Date)->String? {
        let age=now.timeIntervalSince(q.time)
        guard !security.isUS,active,q.security==security,day(q.time)==day(now),tradingDate(now),
              age >= -3,age<=15,Quotes.expecting(now),Quotes.expecting(q.time) else {return nil}
        if let h=high,q.last>=h {high=nil;return "达到上限 "+show(h,security.digits)}
        if let l=low,q.last<=l {low=nil;return "达到下限 "+show(l,security.digits)}
        return nil
    }
}

@MainActor final class Utilities:NSObject,ObservableObject,UNUserNotificationCenterDelegate {
    let updates=UpdateController()
    let shortcut=VisibilityShortcut()
    @Published var shortcutOn=false
    @Published var login=false
    @Published var loginPending=false
    @Published var error=""
    @Published var permission=""
    @Published var latest=""
    @Published var revision=0
    @Published var page=0
    private let defaults=UserDefaults.standard
    private var center:UNUserNotificationCenter?
    var onBadge:((Bool)->Void)?
    func start(toggle:@escaping ()->Void){
        shortcut.action=toggle
        setShortcut(defaults.object(forKey:"shortcutEnabled") as? Bool ?? true)
        readLogin()
        latest=defaults.string(forKey:"lastTrigger") ?? ""
        onBadge?(defaults.bool(forKey:"unreadTrigger"))
        if Bundle.main.bundleIdentifier != nil {
            center=UNUserNotificationCenter.current()
            center?.delegate=self
        }
        updatePermission(request:false)
    }
    func setShortcut(_ enabled:Bool){
        if enabled {
            shortcutOn=shortcut.enable()
            error=shortcutOn ? "":"快捷键被占用，请释放后重新开启。"
        } else {shortcut.disable();shortcutOn=false;error=""}
        defaults.set(enabled,forKey:"shortcutEnabled")
    }
    func readLogin(){
        let status=SMAppService.mainApp.status
        login=status == .enabled || status == .requiresApproval
        loginPending=status == .requiresApproval
    }
    func setLogin(_ enabled:Bool){
        error=""
        let item=SMAppService.mainApp
        do {
            if enabled {
                guard Bundle.main.bundlePath.hasPrefix("/Applications/") || Bundle.main.bundlePath.hasPrefix(NSHomeDirectory()+"/Applications/") else {
                    throw Problem("先把「一眼」拖到「应用程序」，从那里打开再启用。")
                }
                try item.register()
            } else {try item.unregister()}
        } catch let problem as Problem {self.error=problem.text}
        catch {self.error="登录项未能更改。可在系统设置的「登录项」中手动管理。"}
        readLogin()
    }
    func rule(_ security:Security)->AlertRule? {
        guard let data=defaults.data(forKey:"alert."+security.id) else {return nil}
        return try? JSONDecoder().decode(AlertRule.self,from:data)
    }
    private func persist(_ rule:AlertRule,for s:Security){
        let key="alert."+s.id
        if rule.active {defaults.set(try? JSONEncoder().encode(rule),forKey:key)}
        else {defaults.removeObject(forKey:key)}
        revision+=1
    }
    func updatePermission(request:Bool){
        guard let center else {permission="仅在菜单栏提示";return}
        Task {
            if request { _=try? await center.requestAuthorization(options:[.alert]) }
            let status=await center.notificationSettings().authorizationStatus
            switch status {
            case .authorized,.provisional:permission="已允许系统通知"
            case .notDetermined:permission="首次保存时会请求系统通知权限"
            default:permission="通知未开启，仍会在菜单栏显示圆点"
            }
        }
    }
    func save(_ rule:AlertRule,for s:Security) {
        persist(rule,for:s)
        if rule.active {updatePermission(request:true)}
    }
    func markRead(){
        defaults.set(false,forKey:"unreadTrigger")
        onBadge?(false)
    }
    func receive(_ quote:Quote,now:Date) {
        let s=quote.security
        guard var rule=rule(s),let hit=rule.check(quote,for:s,now:now) else {return}
        persist(rule,for:s)
        latest=s.code+" · "+hit+" · "+clock.string(from:quote.time)
        defaults.set(latest,forKey:"lastTrigger")
        defaults.set(true,forKey:"unreadTrigger")
        onBadge?(true)
        let content=UNMutableNotificationContent()
        content.title="一眼"
        content.body="已达到设定价位，请在菜单栏查看。"
        let request=UNNotificationRequest(identifier:UUID().uuidString,content:content,trigger:nil)
        Task { do {try await center?.add(request)} catch {permission="系统通知未送达，请查看菜单栏圆点"} }
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,
        withCompletionHandler completionHandler:@escaping (UNNotificationPresentationOptions)->Void){
        completionHandler([.banner,.list])
    }
}

struct LocalBackup:Codable {
    let format:Int
    let holdings:[String:Settings]
    static func read(from defaults:UserDefaults) throws -> LocalBackup {
        var items=[String:Settings]()
        for (key,value) in defaults.dictionaryRepresentation() {
            let raw=key=="local588260" ? "588260":String(key.dropFirst("position.".count))
            guard let s=Security(raw),key==s.storageKey,let data=value as? Data else {continue}
            items[s.id]=try JSONDecoder().decode(Settings.self,from:data)
        }
        guard !items.isEmpty else {throw Problem("暂时没有可导出的持仓设置。")}
        return LocalBackup(format:1,holdings:items)
    }
    func validated(now:Date) throws -> [String:Data] {
        guard format==1,!holdings.isEmpty,holdings.count<=1000 else {throw Problem("无法识别备份格式。")}
        var changes=[String:Data]()
        for (code,settings) in holdings {
            guard let s=Security(code),s.id==code else {throw Problem("备份中有无效代码。")}
            _=try settings.parse(now:now,security:s)
            changes[s.storageKey]=try JSONEncoder().encode(settings)
        }
        return changes
    }
}
