import SwiftUI
import AppKit
typealias Stored<T> = SwiftUI.State<T>

@MainActor final class Feed: ObservableObject {
    @Published var quote:Quote?
    @Published var now=Date()
    @Published var failed=false
    @Published var busy=false
    @Published var settings=Settings()
    @Published var message=""
    @Published var lots:[Lot]=[]
    @Published var fees:Fees?
    private var next=Date.distantPast
    private var timer:Timer?
    @Published private(set) var security:Security
    private var request:Task<Void,Never>?
    private let defaults:UserDefaults
    @Published private(set) var onboarding:Bool
    var onQuote:((Quote,Date)->Void)?
    var name:String {quote?.name ?? title(security)}
    var recent:[Security] {
        (defaults.stringArray(forKey:"recentCodes") ?? []).compactMap(Security.init).filter{$0 != security}
    }
    func title(_ s:Security)->String {
        defaults.string(forKey:"name."+s.id) ?? (s == .original ? "科创信息ETF华安":"等待报价")
    }
    init(defaults:UserDefaults = .standard,automatic:Bool=true){
        self.defaults=defaults
        let current=Security(defaults.string(forKey:"currentCode") ?? "")
        security=current ?? .original
        onboarding=current == nil && defaults.data(forKey:Security.original.storageKey)==nil
        if !onboarding {restore()}
        guard automatic else {return}
        timer=Timer.scheduledTimer(withTimeInterval:1,repeats:true){ [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tick()
    }
    func restore(){
        settings=Settings();lots=[];fees=nil;message=""
        do {
            let saved=try defaults.data(forKey:security.storageKey).map{try JSONDecoder().decode(Settings.self,from:$0)} ?? Settings()
            try load(saved)
        } catch {message="持仓设置读取失败，请核对"}
    }
    private func load(_ s:Settings) throws {
        let (l,f)=try s.parse(now:Date(),security:security)
        settings=s;lots=l;fees=f;message=""
    }
    func apply(_ s:Settings) throws {
        let data=try JSONEncoder().encode(s)
        try load(s)
        defaults.set(data,forKey:security.storageKey)
    }
    func select(_ result:Quote) {
        let target=result.security
        guard onboarding || target != security else {return}
        request?.cancel()
        let history=onboarding ? []:[security]+recent.filter{$0 != target}
        defaults.set(history.prefix(4).map(\.id),forKey:"recentCodes")
        if !onboarding {defaults.set(name,forKey:"name."+security.id)}
        defaults.set(result.name,forKey:"name."+target.id)
        defaults.set(target.id,forKey:"currentCode")
        security=target;onboarding=false;quote=result;now=Date();busy=false;failed=false
        restore()
        next=now.addingTimeInterval(3)
    }
    func tick(){
        guard !onboarding else {return}
        let current=Date()
        // Avoid redrawing the entire window on idle timer ticks.
        if current>=next || current.timeIntervalSince(now)>=60 ||
            (quote.map {now.timeIntervalSince($0.time)<=15 && current.timeIntervalSince($0.time)>15} ?? false) {
            now=current
        }
        if current>=next {refresh()}
    }
    var expecting:Bool {Quotes.expecting(now)}
    func wake(){
        request?.cancel()
        busy=false
        now=Date()
        refresh()
    }
    func refresh(){
        if busy || onboarding {return}
        busy=true
        let target=security
        request=Task {
            let result=try? await Quotes.fetch(target,previous:quote)
            guard !Task.isCancelled,security==target else {return}
            now=Date()
            if let result {quote=result;onQuote?(result,now)}
            failed = result==nil
            busy=false
            if target.isUS {
                let interval:TimeInterval = failed ? 30 : (USSession.at(now) == .closed ? 60:5)
                next=now.addingTimeInterval(interval)
                return
            }
            let t=moment(now)
            next=now.addingTimeInterval(expecting ? 5 : (failed ? 30 : (t>150000 && t<150200 ? 15:300)))
            if tradingDate(now) {
                for start in ["093000","130000","150010"] {
                    if let d=stamp.date(from:ymd.string(from:now)+start),d>now,d<next {next=d}
                }
            }
        }
    }
    var status:String {
        if failed {return "连接异常"}
        guard let q=quote else {return "连接中"}
        if security.isUS {return q.usStatus(now)}
        if expecting && now.timeIntervalSince(q.time)>15 {return "行情过期"}
        if day(q.time) != day(now) {return "历史报价"}
        if q.live(now) {return "交易中"}
        let t=moment(now)
        if (113000..<130000).contains(t) {return "午休"}
        if (145700..<150000).contains(t) {return "收盘竞价"}
        return t>=150000 ? "已收盘":"非连续交易"
    }
}

@MainActor final class PanelNavigation:ObservableObject {
    @Published var editing=false
    @Published var searching=false
    @Published var inspecting=false
}

private struct VisibilityEye:View {
    let closed:Bool

    var body:some View {
        Canvas { context,_ in
            var lid=Path()
            if closed {
                lid.move(to:CGPoint(x:1,y:4))
                lid.addCurve(to:CGPoint(x:17,y:4),control1:CGPoint(x:5,y:9.8),control2:CGPoint(x:13,y:9.8))
                for (x,y,dx,dy) in [(3.3,6.35,-1.7,1.9),(6.9,8.1,-0.65,2.4),(11.1,8.1,0.65,2.4),(14.7,6.35,1.7,1.9)] {
                    lid.move(to:CGPoint(x:x,y:y))
                    lid.addLine(to:CGPoint(x:x+dx,y:y+dy))
                }
            } else {
                lid.move(to:CGPoint(x:1,y:8.6))
                lid.addCurve(to:CGPoint(x:17,y:8.6),control1:CGPoint(x:5,y:2.8),control2:CGPoint(x:13,y:2.8))
                context.fill(Path(ellipseIn:CGRect(x:6.65,y:6.65,width:4.7,height:4.7)),with:.foreground)
            }
            context.stroke(lid,with:.foreground,style:StrokeStyle(lineWidth:1.35,lineCap:.round))
        }
        .frame(width:18,height:14)
        .foregroundStyle(.secondary)
    }
}

struct Card:View {
    @ObservedObject var model:Feed
    @ObservedObject var navigation:PanelNavigation
    @ObservedObject var appearance:Appearance
    @Environment(\.colorScheme) private var systemScheme
    var openAppearance:()->Void
    var applyStyle:(WatchStyle)->Void
    private var style:WatchStyle {
        model.onboarding || navigation.searching || navigation.editing || navigation.inspecting ? WatchStyle():appearance.style
    }
    @Stored private var pinned=true
    @AppStorage("showSalePnL") private var showSalePnL=true
    @AppStorage("showMarketChange") private var showMarketChange=false
    @AppStorage("showLineReturn") private var showLineReturn=true
    @Stored private var expanded=false
    var hide:()->Void
    var pin:(Bool)->Void
    var resize:(CGSize)->Void
    private var position:Position {Position(lots:model.lots,sameDay:model.security.isUS || (model.security.isFund && model.settings.sameDay == true))}
    private var costPerShare:Decimal? {
        let all=position
        return all.shares>0 ? (all.cost ?? all.grossCost)/Decimal(all.shares):nil
    }
    func metric(_ label:String,_ price:Decimal?, digits:Int?=nil) -> some View {
        VStack(alignment:.leading,spacing:3){
            Text(label).foregroundStyle(.secondary).font(.callout)
            Text(price.map{show($0,digits ?? model.security.digits)} ?? "—").font(.system(size:16,weight:.medium))
        }
    }
    private var pnlToggle:some View {
        let action=showSalePnL ? "隐藏卖出净盈亏":"显示卖出净盈亏"
        return Button {showSalePnL.toggle()} label:{
            VisibilityEye(closed:showSalePnL)
                .frame(width:24,height:20)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(action).accessibilityLabel(action).accessibilityIdentifier("salePnLToggle")
    }
    func pnl(_ result:ResultPNL?, explanation:String="")->some View {
        HStack(spacing:4) {
            Text("卖出净盈亏").foregroundStyle(.secondary).fixedSize()
            pnlToggle
            Spacer()
            if let result {
                let dollars=(result.profit>0 ? "+$":result.profit<0 ? "-$":"$")+show(abs(result.profit))
                Text((model.security.isUS ? dollars:show(result.profit,signed:true))+"  "+show(result.percent,signed:true)+"%")
                    .font(.system(size:16,weight:.semibold))
                    .foregroundStyle(result.profit==0 ? Color.primary : result.profit>0 ? Color.red : Color(red:0.03,green:0.62,blue:0.44))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .help(explanation)
            } else {Text("—").foregroundStyle(.secondary).help(explanation)}
        }
    }
    private var quoteValid:Bool {model.quote != nil && !model.failed && model.status != "行情过期"}
    private func estimate(_ q:Quote) -> (result:ResultPNL,explanation:String)? {
        let all=position
        guard let fees=model.fees,all.shares>0,!all.lots.contains(where:{$0.date>q.tradeDay}) else {return nil}
        let available=all.eligible(on:q.tradeDay)
        let fromBook=q.live(model.now) && available.shares>0 ? q.proceeds(available.shares):nil
        let gross=fromBook ?? q.last*Decimal(available.shares)
        guard let sale=available.sale(gross:gross,fees:fees) else {return nil}
        if q.security.isUS {return (sale,"按全部持仓和所示美元报价估算，费用以本机设置为准")}
        return (sale, fromBook == nil ? "可卖部分按最新价估算，已计入买卖费用":"可卖部分按买盘估算，已计入买卖费用")
    }
    private var quoteHeader:some View {
        let q=model.quote
        let digits=q?.priceDigits ?? model.security.digits
        let change=q?.change ?? 0
        let color:Color = !quoteValid || change==0 ? .primary : change>0 ? .red:Color(red:0.03,green:0.62,blue:0.44)
        let costTitle=position.cost == nil ? "买入均价":"含费成本"
        let basis=q?.us?.session == .post ? "相对当日常规收盘价":"相对昨收"
        return VStack(spacing:1) {
            HStack(spacing:8) {
                Text(q?.priceText ?? "—").font(.system(size:model.security.isUS ? 38:43,weight:.semibold))
                    .minimumScaleFactor(0.5).foregroundStyle(quoteValid ? Color.primary:Color.secondary)
                Spacer(minLength:0)
                if showMarketChange {
                    Text(q?.changePercent.map{show($0,signed:true)+"%"} ?? "—")
                        .font(.system(size:20,weight:.semibold)).foregroundStyle(color)
                        .layoutPriority(1).help("股票涨跌幅，"+basis)
                } else {
                    metric(costTitle,costPerShare,digits:3).layoutPriority(1)
                }
            }
            if showMarketChange {
                HStack(alignment:.firstTextBaseline,spacing:8) {
                    Text("成本").font(.callout).foregroundStyle(.secondary)
                        .help(costTitle).accessibilityLabel(costTitle)
                    Text(costPerShare.map{show($0,3)} ?? "—")
                    Spacer(minLength:0)
                    Text(q?.change.map{show($0,digits,signed:true)} ?? "—")
                        .foregroundStyle(color).help("股票涨跌额，"+basis)
                }.font(.system(size:14,weight:.medium))
            }
        }.lineLimit(1).minimumScaleFactor(0.65)
    }
    private var marketMetrics:some View {
        let q=model.quote
        return HStack {
            if model.security.isUS {
                metric("昨收",q?.previousClose,digits:q?.priceDigits)
                Spacer()
                metric("今开",q?.open,digits:q?.priceDigits)
            } else {
                metric("跌停价",q?.lower);Spacer();metric("今开",q?.open);Spacer();metric("涨停价",q?.upper)
            }
        }
    }
    private var compact:some View {
        let line=style.layout == .line
        let price=quoteValid ? model.quote?.priceText ?? "—":"—"
        let showReturn=line && showLineReturn
        let percent=showReturn && quoteValid ? model.quote.flatMap{estimate($0)?.result.percent}:nil
        return HStack(spacing:0) {
            Text(price).font(.system(size:17,weight:.medium))
                .frame(minWidth:model.security.isFund ? 49:44,alignment:.trailing)
                .accessibilityLabel("现价 "+price)
            if line {
                let cost=costPerShare.map{show($0,3)} ?? "—"
                Text("/").font(.system(size:13)).foregroundStyle(.secondary)
                    .padding(.horizontal,5).accessibilityHidden(true)
                Text(cost).font(.system(size:14)).foregroundStyle(.secondary)
                    .accessibilityLabel((position.cost == nil ? "买入均价 ":"含费成本 ")+cost)
            }
            if showReturn {
                let value=percent.map{show($0,signed:true)+"%"} ?? "—"
                Text(value).font(.system(size:13,weight:.medium))
                    .padding(.leading,12)
                    .accessibilityLabel("个人涨跌幅，按卖出净盈亏估算 "+value)
            }
            if model.security.isUS {Text(model.status).font(.caption).foregroundStyle(.secondary).padding(.leading,6)}
            if !quoteValid && (model.failed || model.quote != nil) {
                Image(systemName:"exclamationmark.triangle").font(.caption).padding(.leading,8).accessibilityLabel(model.status)
            } else if !model.security.isUS && quoteValid && model.status != "交易中" {
                Image(systemName:"clock").font(.caption).foregroundStyle(.secondary).padding(.leading,8).accessibilityLabel(model.status)
            }
        }
        .lineLimit(1)
        .padding(.horizontal,line ? 12:6).padding(.vertical,line ? 7:4)
        .contentShape(Rectangle())
    }
    func amount(_ label:String, _ value:Decimal?, trailing:Bool=false) -> some View {
        VStack(alignment:trailing ? .trailing : .leading,spacing:4) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            Text(value.map { model.security.currencySign + show($0) } ?? "—")
                .font(.system(size:16,weight:.semibold))
                .lineLimit(1).minimumScaleFactor(0.65)
        }
    }
    var amountDisclosure:some View {
        let values = model.failed || model.status=="行情过期" ? nil : model.quote.flatMap { position.amounts(at:$0) }
        let action = expanded ? "收起持仓金额" : (model.security.isUS ? "展开持仓市值":"展开当前市值和已锁定部分")
        return VStack(spacing:6) {
            Button { expanded.toggle() } label:{
                Image(systemName:expanded ? "chevron.up":"chevron.down")
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth:.infinity,minHeight:24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(action)
            .help(action)
            if expanded {
                HStack {
                    amount("当前市值",values?.available)
                        .help(model.security.isUS ? "按全部持仓和所示美元报价计算":"仅计可卖份额的市值，不含已锁定部分，未扣卖出费用")
                    Spacer()
                    if model.security.isUS {
                        amount("持仓成本",position.cost,trailing:true)
                    } else {
                        amount("已锁定",values?.locked,trailing:true)
                            .help("按报价日计算的 T+1 锁定份额市值，未扣卖出费用")
                    }
                }
            }
        }
    }
    @ViewBuilder private var content:some View {
            if model.onboarding || navigation.searching {
                Switcher(model:model,searching:$navigation.searching)
            } else if navigation.editing {
                Editor(model:model,editing:$navigation.editing)
            } else if style.layout != .full {
                compact
            } else {
                VStack(alignment:.leading,spacing:13){
                    HStack(spacing:8){
                        Button {navigation.searching=true} label:{
                            HStack(spacing:6){
                                Text(model.name).font(.system(size:16,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                                Text(model.security.code).font(.callout).foregroundStyle(.secondary).fixedSize()
                                Image(systemName:"magnifyingglass").foregroundStyle(Color.accentColor)
                            }.contentShape(Rectangle())
                        }.help("切换股票代码").accessibilityLabel("切换股票代码，"+model.name+" "+model.security.code)
                        Spacer(minLength:0)
                        if navigation.inspecting {
                            Button {navigation.inspecting=false} label:{Image(systemName:"arrow.down.right.and.arrow.up.left")}
                                .help("返回小窗").accessibilityLabel("返回小窗")
                        }
                        Button(action:openAppearance){Image(systemName:"circle.lefthalf.filled")}.help("浮窗外观（⌘,）").accessibilityLabel("浮窗外观")
                        Button{pinned.toggle();pin(pinned)}label:{Image(systemName:pinned ? "pin.fill":"pin")}.help("切换置顶")
                        Button{navigation.editing=true}label:{Image(systemName:"slider.horizontal.3")}.help("管理持仓")
                        Button(action:hide){Image(systemName:"xmark")}.help("隐藏到菜单栏（⌘W）").accessibilityLabel("隐藏到菜单栏")
                    }.buttonStyle(.plain)
                    quoteHeader
                    if !model.message.isEmpty {Text(model.message).foregroundStyle(.orange)}
                    if position.shares==0 {
                        Button("添加买入记录"){navigation.editing=true}.frame(maxWidth:.infinity).controlSize(.large)
                    } else if let q=model.quote, model.lots.contains(where:{$0.date>q.tradeDay}) {
                        Text("报价早于买入日，等待新行情")
                    } else if showSalePnL {
                        if quoteValid, let q=model.quote, let sale=estimate(q) {pnl(sale.result,explanation:sale.explanation)}
                        else {pnl(nil,explanation:quoteValid ? "当前没有可卖份额":"等待有效报价")}
                    }
                    if position.shares>0 && !showSalePnL {
                        HStack(spacing:7) {
                            pnlToggle
                            Rectangle().fill(Color(nsColor:.separatorColor)).frame(height:1)
                        }.padding(.vertical,-8)
                    } else {
                        Divider()
                    }
                    marketMetrics
                    HStack {
                        Circle().fill(model.failed || model.status=="行情过期" ? Color.orange : model.status=="交易中" ? Color.green : Color.secondary).frame(width:7,height:7)
                        Text(model.status)
                        if let q=model.quote {Text(q.source+" · "+q.timestampText)}
                        Spacer()
                        Button{model.refresh()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).disabled(model.busy).help("刷新行情")
                    }.font(.caption).foregroundStyle(.secondary)
                    if position.shares>0 {
                        amountDisclosure.padding(.top,-8)
                    }
                }.frame(width:310).padding([.horizontal,.top],19).padding(.bottom,expanded || position.shares==0 ? 17:6)
            }
    }
    var body:some View {
        let current=style
        let radius:CGFloat=current.layout == .full ? 20:current.layout == .line ? 12:8
        return WatchSize(factor:current.scale) {
            content.monospacedDigit()
                .fixedSize()
                .background(WatchBackground(surface:current.surface,radius:radius))
                .environment(\.colorScheme,current.scheme ?? systemScheme)
                .scaleEffect(current.scale,anchor:.topLeading)
        }
        .fixedSize()
        .onChange(of:current,initial:true){ _,new in applyStyle(new) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            DispatchQueue.main.async { resize(size) }
        }
    }
}
final class FloatingPanel:NSPanel {
    var compact=false
    var inspect:(()->Void)?
    var restoreOnClick:(()->Bool)?
    var restore:(()->Void)?
    private var press:NSEvent?
    private var pendingClick:DispatchWorkItem?
    var configure:(()->Void)?
    var zoom:((Int)->Void)?
    var closeHandler:(()->Void)?
    override var canBecomeKey:Bool {true}
    func cancelClick(){
        pendingClick?.cancel()
        pendingClick=nil
        press=nil
    }
    override func sendEvent(_ event:NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {cancelClick()}
        if let configure,event.type == .rightMouseDown,!(firstResponder is NSTextView) {
            configure()
            return
        }
        if compact && event.type == .leftMouseDown {
            makeKey()
            if event.clickCount==2 {inspect?()}
            else if restoreOnClick?()==true {press=event}
            else {performDrag(with:event)}
            return
        }
        if let down=press {
            if event.type == .leftMouseDragged {
                let start=down.locationInWindow,point=event.locationInWindow
                if hypot(point.x-start.x,point.y-start.y)>=3 {
                    press=nil
                    performDrag(with:down)
                }
                return
            }
            if event.type == .leftMouseUp {
                press=nil
                // A drag or double-click must not expose the previous layout.
                let action=DispatchWorkItem { [weak self] in
                    guard let self,self.isVisible,self.compact,self.restoreOnClick?()==true else {return}
                    self.restore?()
                }
                pendingClick=action
                DispatchQueue.main.asyncAfter(deadline:.now()+NSEvent.doubleClickInterval,execute:action)
                return
            }
        }
        super.sendEvent(event)
    }
    override func performClose(_ sender:Any?) {
        if let closeHandler {closeHandler()} else {orderOut(sender)}
    }

    // Keep shortcuts local to this panel, including when a text field is focused.
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        let flags=event.modifierFlags.intersection([.command,.option,.control,.shift])
        if isKeyWindow && flags == [.command,.shift] && event.charactersIgnoringModifiers=="+" && zoom != nil {
            zoom?(1)
            return true
        }
        if isKeyWindow && flags == .command {
            if event.keyCode==43,let configure {configure();return true}
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "w": performClose(nil);return true
            case "q": NSApp.terminate(nil);return true
            case "," where configure != nil: configure?();return true
            case "=" where zoom != nil, "+" where zoom != nil: zoom?(1);return true
            case "-" where zoom != nil: zoom?(-1);return true
            default: break
            }
        }
        return super.performKeyEquivalent(with:event)
    }
}
@MainActor final class AppDelegate:NSObject,NSApplicationDelegate {
    private var panel:FloatingPanel!
    private var statusItem:NSStatusItem!
    private let navigation=PanelNavigation()
    private let appearance=Appearance()
    private lazy var model=Feed()
    private let tools=Utilities()
    private var unreadAlert=false
    private var preferences:FloatingPanel?
    private var compactOrigin:NSPoint?

    private func fit(_ window:NSWindow,size:CGSize){
        guard size.width>0,size.height>0,window.frame.size != size else {return}
        var anchor=NSPoint(x:window.frame.minX,y:window.frame.maxY)
        if window===panel && panel.compact,let saved=compactOrigin {
            anchor=saved
            compactOrigin=nil
        }
        let visible=(window.screen ?? panel.screen ?? NSScreen.main)?.visibleFrame
        window.setFrame(watchFrame(size:size,topLeft:anchor,visible:visible),display:true)
    }
    private func setEffects(_ style:WatchStyle) {
        if panel.compact && style.layout == .full && appearance.style.layout != .full {
            compactOrigin=NSPoint(x:panel.frame.minX,y:panel.frame.maxY)
        }
        if appearance.style.layout == .full {compactOrigin=nil}
        panel.compact=style.layout != .full
        panel.alphaValue=style.opacity
        panel.hasShadow=style.layout == .full && style.surface == .glass && style.opacity>=0.85
    }
    private func hideAll(){
        panel.cancelClick()
        preferences?.orderOut(nil)
        panel.orderOut(nil)
        if !navigation.editing && !navigation.searching {navigation.inspecting=false}
    }
    private func finishAppearance(){
        preferences?.orderOut(nil)
        if panel.isVisible {panel.makeKeyAndOrderFront(nil)}
    }
    @objc private func configure(){openPreferences(0)}
    @objc private func editAlert(){openPreferences(1)}
    @objc private func showUpdate(){
        openPreferences(2)
        if tools.updates.available == nil {tools.updates.check()}
    }
    private func updateBadge(){
        let update = tools.updates.available != nil
        let marked = unreadAlert || update
        statusItem.button?.title=marked ? " •":""
        statusItem.button?.imagePosition=marked ? .imageLeading:.imageOnly
        let labels = [unreadAlert ? "到价提醒":nil, update ? "新版本":nil].compactMap{$0}
        statusItem.button?.toolTip=marked ? "一眼 · 有"+labels.joined(separator:"和")+"，右键查看":"一眼 · 单击显示或隐藏，右键打开菜单"
    }
    @objc private func general(){openPreferences(2)}
    private func openPreferences(_ page:Int){
        tools.page=page
        guard !navigation.editing && !navigation.searching else {return}
        panel.cancelClick()
        navigation.inspecting=false
        if !panel.isVisible {showPanel()}
        if preferences==nil {
            let window=FloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            window.title="一眼设置"
            window.isOpaque=false
            window.backgroundColor = .clear
            window.hasShadow=true
            window.level = .floating
            window.hidesOnDeactivate=false
            window.isMovableByWindowBackground=true
            window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
            window.closeHandler={ [weak self] in self?.finishAppearance() }
            let view=Preferences(appearance:appearance,tools:tools,model:model,done:{ [weak self] in self?.finishAppearance() })
                .onGeometryChange(for:CGSize.self){$0.size} action:{ [weak self,weak window] size in
                    DispatchQueue.main.async {
                        guard let self,let window else {return}
                        self.fit(window,size:size)
                    }
                }
            let host=NSHostingController(rootView:view)
            host.sizingOptions=[]
            window.contentViewController=host
            window.setContentSize(host.view.fittingSize)
            preferences=window
        }
        guard let window=preferences else {return}
        if !window.isVisible,let visible=panel.screen?.visibleFrame {
            let size=window.frame.size, anchor=panel.frame
            let right=anchor.minX+max(anchor.width,348)+16
            let x=right+size.width<=visible.maxX ? right:anchor.minX-size.width-16
            window.setFrameTopLeftPoint(NSPoint(x:max(visible.minX,min(x,visible.maxX-size.width)),
                                                 y:min(visible.maxY,max(anchor.maxY,visible.minY+size.height))))
        }
        window.makeKeyAndOrderFront(nil)
    }
    @objc private func resetAppearance(){
        navigation.inspecting=false
        appearance.reset()
        showPanel()
    }
    @objc private func discreet(){
        panel.cancelClick()
        navigation.inspecting=false
        appearance.toggleDiscreet()
        finishAppearance()
        showPanel()
    }

    private func installMenuBarIcon() {
        statusItem=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        guard let button=statusItem.button else {return}
        let icon=NSImage(size:NSSize(width:19,height:17),flipped:false) { _ in
            NSColor.black.setFill()
            for (x,y,r) in [(1.8,8.5,1.35),(4.9,12.0,1.35),(9.5,14.0,1.35),
                            (14.1,12.0,1.35),(17.2,8.5,1.35),(14.1,5.0,1.35),
                            (9.5,3.0,1.35),(4.9,5.0,1.35),(9.5,8.5,2.4)] {
                NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
            }
            return true
        }
        icon.isTemplate=true
        button.image=icon
        statusItem.length=NSStatusItem.variableLength
        button.setAccessibilityLabel("一眼")
        button.toolTip="一眼 · 单击显示或隐藏，右键打开菜单"
        button.target=self
        button.action=#selector(iconClicked(_:))
        button.sendAction(on:[.leftMouseUp,.rightMouseUp])
    }

    @objc private func iconClicked(_ sender:NSStatusBarButton) {
        let event=NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control)==true {
            let menu=NSMenu()
            func add(_ title:String,_ action:Selector,_ key:String="") {
                menu.addItem(withTitle:title,action:action,keyEquivalent:key).target=self
            }
            add(panel.isVisible ? "隐藏盯盘窗口":"显示盯盘窗口",#selector(togglePanel))
            menu.addItem(.separator())
            if !navigation.editing && !navigation.searching {
                add("通用设置与备份…",#selector(general))
                add(tools.updates.available.map { "● 新版本 "+$0.version+"…" } ?? "检查更新…",#selector(showUpdate))
            }
            if !model.onboarding && !navigation.editing && !navigation.searching {
                if !model.security.isUS {add("到价提醒…",#selector(editAlert))}
                add("浮窗外观…",#selector(configure),",")
                add(appearance.toggleTitle,#selector(discreet))
                add("恢复默认外观",#selector(resetAppearance))
                menu.addItem(.separator())
            }
            // Never replace an unfinished purchase form or search.
            if !model.onboarding && !navigation.editing {add("切换股票代码…",#selector(search))}
            if !model.onboarding && !navigation.searching {add("管理持仓…",#selector(editHoldings))}
            menu.addItem(.separator())
            add("退出一眼",#selector(quit),"q")
            statusItem.menu=menu
            sender.performClick(nil)
            statusItem.menu=nil
        } else {
            togglePanel()
        }
    }

    @objc private func togglePanel() {
        if panel.isVisible {hideAll()} else {showPanel()}
    }
    @objc private func search() {finishAppearance();navigation.searching=true;showPanel()}
    @objc private func editHoldings() {finishAppearance();navigation.editing=true;showPanel()}
    @objc private func quit() {NSApp.terminate(nil)}

    private func showPanel() {
        if panel.screen==nil {panel.center()}
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if preferences?.isVisible==true {preferences?.makeKeyAndOrderFront(nil)}
        else if panel != nil {showPanel()}
        return false
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        panel=FloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title="一眼"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent=true
        panel.isMovableByWindowBackground=true
        panel.isOpaque=false
        panel.backgroundColor = .clear
        panel.hasShadow=true
        panel.hidesOnDeactivate=false
        panel.level = .floating
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.configure={ [weak self] in self?.configure() }
        panel.restoreOnClick={ [weak self] in self?.appearance.isDiscreet == true }
        panel.restore={ [weak self] in self?.discreet() }
        panel.inspect={ [weak self] in
            self?.finishAppearance()
            self?.navigation.inspecting=true
        }
        panel.zoom={ [weak self] direction in
            guard let self,!self.navigation.editing,!self.navigation.searching,!self.navigation.inspecting else {return}
            self.appearance.zoom(direction)
        }
        panel.closeHandler={ [weak self] in self?.hideAll() }
        model.onQuote={ [weak self] q,time in self?.tools.receive(q,now:time) }
        let card=Card(model:model,navigation:navigation,appearance:appearance,
            openAppearance:{ [weak self] in self?.configure() },
            applyStyle:{ [weak self] style in self?.setEffects(style) },
            hide:{ [weak self] in self?.hideAll() },
            pin:{ [weak self] on in self?.panel.level=on ? .floating:.normal },
            resize:{ [weak self] size in
                guard let self else {return}
                self.fit(self.panel,size:size)
            })
        let hosting=NSHostingController(rootView:card)
        hosting.sizingOptions=[]
        panel.contentViewController=hosting
        panel.setContentSize(NSSize(width:348,height:248))
        panel.center()
        installMenuBarIcon()
        tools.onBadge={ [weak self] unread in
            self?.unreadAlert=unread
            self?.updateBadge()
        }
        tools.updates.changed={ [weak self] in self?.updateBadge() }
        tools.updates.canRestart={ [weak self] in
            guard let self else {return false}
            return !self.navigation.editing && !self.navigation.searching
        }
        tools.updates.start()
        tools.start { [weak self] in self?.togglePanel() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(didWake),name:NSWorkspace.didWakeNotification,object:nil)
        showPanel()
    }
    @objc private func didWake(){model.wake();tools.updates.checkIfDue()}
    func applicationWillTerminate(_ notification:Notification){
        tools.shortcut.disable()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}
#if !RELEASE_CHECKS
@main struct Starter {
    @MainActor static func main(){
        let app=NSApplication.shared
        let delegate=AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
}

#endif
