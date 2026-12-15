import SwiftUI

@main struct AppearanceChecks {
    static func main() throws {
        for layout in WatchLayout.allCases {
            for surface in WatchSurface.allCases {
                for scale in [0.55,0.7,1,1.5] {
                    for opacity in [0.1,0.45,1.0] {
                        let style=WatchStyle(layout:layout,surface:surface,scale:scale,opacity:opacity)
                        let data=try JSONEncoder().encode(style)
                        let loaded=try JSONDecoder().decode(WatchStyle.self,from:data)
                        precondition(style.valid && loaded==style)
                        var state=AppearanceState()
                        state.update(style)
                        state.toggleDiscreet()
                        precondition(state.previous==style && state.style == .discreet)
                        state.update(WatchStyle(layout:.mini,surface:.dark,scale:0.65,opacity:0.55))
                        state=try JSONDecoder().decode(AppearanceState.self,from:JSONEncoder().encode(state))
                        state.toggleDiscreet()
                        precondition(state.previous==nil && state.style==style)
                    }
                }
            }
        }
        precondition(!WatchStyle(scale:0).valid && !WatchStyle(opacity:0).valid)
        precondition(WatchStyle.discreet.layout == .mini && WatchStyle.discreet.surface == .clear)
        var oldPreset=AppearanceState(legacy:.discreet)
        oldPreset.toggleDiscreet()
        precondition(oldPreset.style==WatchStyle() && oldPreset.previous==nil)
        oldPreset.toggleDiscreet()
        oldPreset.update(WatchStyle(layout:.line))
        precondition(oldPreset.previous==nil)
        let visible=NSRect(x:-1440,y:32,width:1440,height:840)
        let anchor=NSPoint(x:-50,y:52)
        let mini=watchFrame(size:CGSize(width:46,height:16),topLeft:anchor,visible:visible)
        let full=watchFrame(size:CGSize(width:348,height:260),topLeft:anchor,visible:visible)
        precondition(full.maxX==visible.maxX && full.minY==visible.minY)
        precondition(visible.contains(mini) && mini.minX==anchor.x && mini.maxY==anchor.y)
        precondition(watchFrame(size:mini.size,topLeft:anchor,visible:visible)==mini)
        for layout in WatchLayout.allCases {precondition(NSImage(systemSymbolName:layout.icon,accessibilityDescription:nil) != nil)}
        print("通过 144 组外观存储与还原、极限值、边缘定位、图标检查")
    }
}
