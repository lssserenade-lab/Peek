import SwiftUI

enum WatchLayout:String,CaseIterable,Codable {
    case full="完整", line="单行", mini="迷你"
    var icon:String {
        switch self {
        case .full:return "rectangle.grid.1x2"
        case .line:return "text.justify.left"
        case .mini:return "textformat.123"
        }
    }
}

enum WatchSurface:String,CaseIterable,Codable {
    case glass="磨砂", light="浅雾", dark="墨色", clear="无底"
}

func watchFrame(size:CGSize,topLeft:NSPoint,visible:NSRect?)->NSRect {
    var origin=NSPoint(x:topLeft.x,y:topLeft.y-size.height)
    if let visible {
        origin.x=max(visible.minX,min(origin.x,visible.maxX-size.width))
        origin.y=max(visible.minY,min(origin.y,visible.maxY-size.height))
    }
    return NSRect(origin:origin,size:size)
}

struct WatchStyle:Codable,Equatable {
    var layout:WatchLayout = .full
    var surface:WatchSurface = .glass
    var scale:Double = 1
    var opacity:Double = 1
    var whiteText=false

    static let sizeRange=0.55...1.50
    static let alphaRange=0.10...1.00
    static let discreet=WatchStyle(layout:.mini,surface:.clear,scale:0.70,opacity:0.45)

    var valid:Bool {Self.sizeRange.contains(scale) && Self.alphaRange.contains(opacity)}
    var scheme:ColorScheme? {
        switch surface {
        case .glass: return nil
        case .light: return .light
        case .dark: return .dark
        case .clear: return whiteText ? .dark:.light
        }
    }
}

struct AppearanceState:Codable,Equatable {
    var style:WatchStyle
    var previous:WatchStyle?

    init(legacy:WatchStyle=WatchStyle()) {
        style=legacy
        // The original preset did not keep a backup.
        if legacy == .discreet {previous=WatchStyle()}
    }

    mutating func toggleDiscreet() {
        if let previous {
            style=previous
            self.previous=nil
        } else {
            previous=style
            style = .discreet
        }
    }
    mutating func update(_ newStyle:WatchStyle) {
        if newStyle.layout != .mini {previous=nil}
        style=newStyle
    }
}

@MainActor final class Appearance:ObservableObject {
    private static let key="watchAppearance.v2"
    @Published private var state:AppearanceState {
        didSet {
            if oldValue != state, let data=try? JSONEncoder().encode(state) {
                UserDefaults.standard.set(data,forKey:Self.key)
            }
        }
    }
    var style:WatchStyle {
        get {state.style}
        set {state.update(newValue)}
    }
    var isDiscreet:Bool {state.previous != nil}
    var toggleTitle:String {isDiscreet ? "退出低调模式":"低调模式"}
    func toggleDiscreet(){state.toggleDiscreet()}
    init(){
        if let data=UserDefaults.standard.data(forKey:Self.key),
           let saved=try? JSONDecoder().decode(AppearanceState.self,from:data),
           saved.style.valid,saved.previous?.valid != false {
            state=saved
        } else if let data=UserDefaults.standard.data(forKey:"watchAppearance.v1"),
           let saved=try? JSONDecoder().decode(WatchStyle.self,from:data),saved.valid {
            state=AppearanceState(legacy:saved)
        } else {state=AppearanceState()}
    }
    func reset() {
        style=WatchStyle()
        UserDefaults.standard.set(false,forKey:"showMarketChange")
    }
    func zoom(_ direction:Int) {
        let steps=(style.scale*20).rounded()+Double(direction)
        style.scale=max(WatchStyle.sizeRange.lowerBound,min(WatchStyle.sizeRange.upperBound,steps/20))
    }
}

// Report the scaled size to AppKit as well as transforming the contents.
// A small window should not intercept clicks outside its visible bounds.
struct WatchSize:Layout {
    let factor:CGFloat
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize {
        guard let view=subviews.first else {return .zero}
        let natural=view.sizeThatFits(.unspecified)
        return CGSize(width:ceil(natural.width*factor),height:ceil(natural.height*factor))
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        subviews.first?.place(at:bounds.origin,anchor:.topLeading,proposal:.unspecified)
    }
}

struct WatchBackground:View {
    let surface:WatchSurface
    let radius:CGFloat
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:radius,style:.continuous)
        switch surface {
        case .glass: shape.fill(.regularMaterial)
        case .light: shape.fill(Color(white:0.98).opacity(0.74))
        case .dark: shape.fill(Color(red:0.10,green:0.115,blue:0.14).opacity(0.80))
        case .clear: Color.clear
        }
    }
}

struct AppearanceSettings:View {
    @ObservedObject var appearance:Appearance
    @AppStorage("showMarketChange") private var showMarketChange=false
    @AppStorage("showLineReturn") private var showLineReturn=true
    private var style:WatchStyle {appearance.style}

    private func slider(_ label:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack(spacing:10){
            Text(label).frame(width:54,alignment:.leading)
            Slider(value:value,in:range,step:0.05).accessibilityLabel(label)
            Text("\(Int((value.wrappedValue*100).rounded()))%")
                .monospacedDigit().foregroundStyle(.secondary).frame(width:42,alignment:.trailing)
        }
    }
    private func styleTile(_ surface:WatchSurface)->some View {
        let chosen=style.surface==surface
        return Button {
            appearance.style.surface=surface
        } label:{
            VStack(spacing:5) {
                ZStack {
                    LinearGradient(colors:[Color(red:0.68,green:0.82,blue:0.89),Color(red:0.82,green:0.76,blue:0.92)],startPoint:.topLeading,endPoint:.bottomTrailing)
                    Text("2.013").font(.system(size:12,weight:.medium).monospacedDigit())
                        .foregroundStyle(surface == .dark || (surface == .clear && style.whiteText) ? Color.white:Color.black.opacity(0.8))
                        .padding(.horizontal,7).padding(.vertical,4)
                        .background(WatchBackground(surface:surface,radius:6))
                        .environment(\.colorScheme,.light)
                }
                .frame(height:44).clipShape(RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(chosen ? Color.accentColor:Color.clear,lineWidth:2))
                Text(surface.rawValue).font(.callout).foregroundStyle(chosen ? Color.accentColor:Color.secondary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(surface.rawValue)
            .accessibilityAddTraits(chosen ? .isSelected:[])
    }

    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:3) {
                ForEach(WatchLayout.allCases,id:\.self) { item in
                    let active=style.layout==item
                    Button {appearance.style.layout=item} label:{
                        HStack(spacing:6) {
                            Image(systemName:item.icon).font(.callout)
                            Text(item.rawValue)
                        }
                        .frame(maxWidth:.infinity,minHeight:28)
                        .foregroundStyle(active ? Color.white:Color.primary)
                        .background(active ? Color.accentColor:Color.clear,in:RoundedRectangle(cornerRadius:7))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(item.rawValue)
                        .accessibilityAddTraits(active ? .isSelected:[])
                }
            }.padding(3).background(Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
            Group {
                switch style.layout {
                case .full: Toggle("在现价右侧显示股票涨跌幅和涨跌额",isOn:$showMarketChange)
                case .line: Toggle("在现价和成本价后显示个人涨跌幅",isOn:$showLineReturn)
                case .mini: Text(appearance.isDiscreet ? "单击现价恢复原外观，双击查看详情":"双击查看详情，右键调节外观")
                }
            }.font(.callout).foregroundStyle(.secondary).frame(height:18).padding(.top,-6)
            HStack(spacing:9) {
                ForEach(WatchSurface.allCases,id:\.self) { surface in styleTile(surface) }
            }
            if style.surface == .clear {
                Picker("文字颜色",selection:$appearance.style.whiteText) {
                    Text("深色").tag(false)
                    Text("浅色").tag(true)
                }.pickerStyle(.segmented)
            }
            Divider()
            VStack(spacing:10){
                slider("大小",$appearance.style.scale,WatchStyle.sizeRange)
                slider("不透明度",$appearance.style.opacity,WatchStyle.alphaRange)
            }
            HStack {
                Button("恢复默认"){appearance.reset()}.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                Button {appearance.toggleDiscreet()} label:{
                    Label(appearance.toggleTitle,systemImage:appearance.isDiscreet ? "arrow.uturn.backward":"moon")
                }.help(appearance.isDiscreet ? "恢复开启前的布局、大小与透明度":"只显示现价 · 无底 · 大小 70% · 不透明度 45%")
            }
        }.frame(width:302)
    }
}
