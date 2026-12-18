import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

struct Preferences:View {
    @ObservedObject var appearance:Appearance
    @ObservedObject var tools:Utilities
    @ObservedObject var model:Feed
    let done:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack(spacing:12) {
                Picker("设置",selection:$tools.page) {
                    Text("浮窗外观").tag(0)
                    Text("到价提醒").tag(1)
                    Text("通用").tag(2)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth:.infinity)
                Button("完成",action:done).keyboardShortcut(.cancelAction)
            }
            switch tools.page {
            case 1:
                if model.onboarding {
                    Text("先选择一只股票，再设置到价提醒。").foregroundStyle(.secondary)
                } else if model.security.isUS {
                    Text("美股暂不支持到价提醒。").foregroundStyle(.secondary)
                } else {
                    AlertEditor(tools:tools,model:model).id(model.security.id)
                }
            case 2:
                GeneralSettings(tools:tools,model:model)
            default:
                AppearanceSettings(appearance:appearance)
            }
        }.frame(width:302).padding(20)
        .background(.regularMaterial,in:RoundedRectangle(cornerRadius:18,style:.continuous))
        .fixedSize()
    }
}

private struct AlertEditor:View {
    @ObservedObject var tools:Utilities
    @ObservedObject var model:Feed
    @Stored private var high=""
    @Stored private var low=""
    @Stored private var message=""
    @Stored private var invalid=false
    private func fill(){
        let rule=tools.rule(model.security)
        high=rule?.high?.description ?? ""
        low=rule?.low?.description ?? ""
        tools.markRead()
    }
    private func save(clear:Bool){
        do {
            let rule=try AlertRule(high:clear ? "":high,low:clear ? "":low,security:model.security)
            tools.save(rule,for:model.security)
            invalid=false
            message=rule.active ? "已保存，将从下一次有效报价开始检查。":"已关闭本代码的提醒。"
        } catch {invalid=true;message=error.localizedDescription}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            HStack {
                Text(model.name).font(.headline).lineLimit(1)
                Spacer()
                Text(model.security.id).foregroundStyle(.secondary)
            }
            HStack {
                Text("达到上限")
                TextField("选填",text:$high).multilineTextAlignment(.trailing)
                Text("元")
            }
            HStack {
                Text("达到下限")
                TextField("选填",text:$low).multilineTextAlignment(.trailing)
                Text("元")
            }
            Text("仅检查正在查看的代码。交易时段内每个方向提醒一次，触发后自动清空。切换代码会暂停原代码的提醒。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("清空提醒"){save(clear:true)}.disabled(tools.rule(model.security)==nil)
                Spacer()
                Button("保存提醒"){save(clear:false)}.buttonStyle(.borderedProminent)
            }
            if !message.isEmpty {Text(message).font(.callout).foregroundStyle(invalid ? Color.red:Color.secondary)}
            Divider()
            Label(tools.permission,systemImage:"bell").font(.callout).foregroundStyle(.secondary)
            if !tools.latest.isEmpty {
                Text("最近触发").font(.headline)
                Text(tools.latest).font(.callout).monospacedDigit()
            }
        }.textFieldStyle(.roundedBorder)
        .onAppear {fill();tools.updatePermission(request:false)}
        .onChange(of:tools.revision){_,_ in fill()}
    }
}

private struct GeneralSettings:View {
    @ObservedObject var tools:Utilities
    @ObservedObject var model:Feed
    @Stored private var result=""
    private func exportBackup(){
        do {
            let archive=try LocalBackup.read(from:.standard)
            let data=try JSONEncoder().encode(archive)
            guard data.count<=8*1024*1024 else {throw Problem("备份超过 8 MB。")}
            let panel=NSSavePanel()
            panel.nameFieldStringValue="一眼-持仓-"+ymd.string(from:Date())+".json"
            panel.allowedContentTypes=[.json]
            panel.message="包含持仓及费率，请保存在私人位置。"
            guard panel.runModal() == .OK,let url=panel.url else {return}
            try data.write(to:url,options:.atomic)
            result="已导出 "+String(archive.holdings.count)+" 个代码的持仓设置。"
        } catch {result=error.localizedDescription}
    }
    private func importBackup(){
        do {
            let panel=NSOpenPanel()
            panel.allowedContentTypes=[.json];panel.allowsMultipleSelection=false
            guard panel.runModal() == .OK,let url=panel.url else {return}
            let info=try url.resourceValues(forKeys:[.fileSizeKey])
            guard let size=info.fileSize,size<=8*1024*1024 else {throw Problem("备份超过 8 MB。")}
            let backup=try JSONDecoder().decode(LocalBackup.self,from:Data(contentsOf:url))
            let changes=try backup.validated(now:Date())
            let confirm=NSAlert()
            confirm.messageText="导入 "+String(changes.count)+" 个代码的持仓设置？"
            confirm.informativeText="同一代码的记录和费率会被覆盖，其他代码保持不变。\n"+backup.holdings.keys.sorted().prefix(8).joined(separator:"、")
            confirm.addButton(withTitle:"取消")
            confirm.addButton(withTitle:"确认导入")
            guard confirm.runModal() == .alertSecondButtonReturn else {return}
            for (key,value) in changes {UserDefaults.standard.set(value,forKey:key)}
            model.restore()
            result="已导入。切换到相应代码即可查看。"
        } catch {result=error.localizedDescription}
    }

    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Toggle("登录 Mac 时打开一眼",isOn:Binding(get:{tools.login},set:tools.setLogin))
            if tools.loginPending {Text("需要在登录项中允许一眼。").font(.caption)}
            if tools.loginPending || !tools.error.isEmpty {
                Button("打开登录项设置"){SMAppService.openSystemSettingsLoginItems()}
            }
            Toggle("全局显示或隐藏浮窗　⌃⌥⌘G",isOn:Binding(get:{tools.shortcutOn},set:tools.setShortcut))
            if !tools.error.isEmpty {Text(tools.error).font(.callout).foregroundStyle(.orange)}
            Divider()
            Text("本机持仓").font(.headline)
            HStack {
                Button("导出备份…",action:exportBackup)
                Button("导入备份…",action:importBackup)
            }
            if !result.isEmpty {Text(result).font(.callout).foregroundStyle(.secondary)}
            Text("备份含买入记录和费率，未加密。分享安装包时请勿附上备份。")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Text("一眼 · 1.1.0 测试版 2").font(.headline)
            Text("持仓保存在本机。查询时向交易所、腾讯或新浪行情发送代码，报价可能延迟。美股盈亏按全部持仓估算，其他按可卖持仓估算，实际费用以交割单为准。")
                .font(.callout).foregroundStyle(.secondary)
        }.fixedSize(horizontal:false,vertical:true)
        .onAppear {tools.readLogin()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in tools.readLogin()}
    }
}
