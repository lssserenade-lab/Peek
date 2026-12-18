import SwiftUI

struct Switcher:View {
    @ObservedObject var model:Feed
    @Binding var searching:Bool
    @Stored private var input=""
    @Stored private var preview:Quote?
    @Stored private var failure=""
    @Stored private var retry=0
    @FocusState private var focused:Bool

    private struct Search:Hashable { let input:String, retry:Int }
    private var target:Security? {Security(input)}
    private var result:Quote? {
        guard let q=preview,q.security==target, (model.onboarding || q.security != model.security),
              q.security.isUS || !Quotes.expecting(Date()) || Date().timeIntervalSince(q.time)<=15 else {return nil}
        return q
    }
    private func lookup(_ key:Search) async {
        preview=nil;failure=""
        guard let s=Security(key.input),model.onboarding || s != model.security else {return}
        do {
            try await Task.sleep(nanoseconds:250_000_000)
            while !Task.isCancelled {
                let fresh=try await Quotes.fetch(s,previous:preview)
                try Task.checkCancellation()
                guard input==key.input,retry==key.retry else {return}
                preview=fresh
                try await Task.sleep(nanoseconds:5_000_000_000)
            }
        } catch {
            guard !Task.isCancelled,input==key.input,retry==key.retry else {return}
            preview=nil
            failure=(error as? Problem)?.text ?? "连接失败，请稍后重试"
        }
    }
    @ViewBuilder private var response:some View {
        if input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            Text("支持沪深 A 股、部分 ETF、北交所 920 股票和美股").foregroundStyle(.secondary)
        } else if target==nil {
            Text(input.allSatisfy({$0.isNumber}) && input.count<6 ? "请输入完整的 6 位代码":"请核对代码和交易所，暂不支持该格式").foregroundStyle(.secondary)
        } else if !model.onboarding && target==model.security {
            Text("正在查看 "+model.name).foregroundStyle(.secondary)
        } else if let q=result {
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Text(q.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text(q.priceText).font(.system(size:19,weight:.semibold))
                }
                HStack {
                    Text(q.security.id)
                    Spacer()
                    Text((q.security.isUS ? q.usStatus(Date())+" · ":"")+q.source+" · "+q.timestampText)
                }.font(.caption).foregroundStyle(.secondary)
            }
        } else if !failure.isEmpty {
            HStack {
                Text(failure).foregroundStyle(.orange)
                Spacer()
                Button("重试"){retry+=1}
            }
        } else {
            HStack {ProgressView().controlSize(.small);Text("正在查询…").foregroundStyle(.secondary)}
        }
    }
    var body:some View {
        let key=Search(input:input,retry:retry)
        return VStack(alignment:.leading,spacing:14){
            HStack {
                if model.onboarding {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:42,height:42)
                    Text("欢迎使用一眼").font(.system(size:18,weight:.semibold))
                    Spacer()
                    Button {NSApp.terminate(nil)} label:{Image(systemName:"xmark")}.buttonStyle(.plain).help("退出一眼")
                } else {
                    Text("切换股票代码").font(.system(size:17,weight:.semibold))
                    Spacer()
                    Button("取消"){searching=false}.keyboardShortcut(.cancelAction)
                }
            }
            if model.onboarding {
                Text("输入证券代码，再核对名称。美股按美元计价，报价可能延迟。")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)

            }
            TextField("如 600519、AAPL 或 QQQ",text:$input)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                .accessibilityLabel("股票代码")
            response.font(.callout).frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                .padding(10).background(Color.accentColor.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
            if !model.onboarding && !model.recent.isEmpty {
                VStack(alignment:.leading,spacing:8) {
                    Text("最近查看").font(.callout).foregroundStyle(.secondary)
                    ForEach(model.recent) { s in
                        Button {input=s.code} label:{
                            HStack {
                                Text(model.title(s)).lineLimit(1)
                                Spacer()
                                Text(s.id).foregroundStyle(.secondary)
                                Image(systemName:"arrow.up.left").font(.caption).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            HStack {
                Text(target?.isUS == true ? "美股持仓以美元计价":"右键菜单栏图标可打开设置").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(model.onboarding ? "开始盯盘":"切换"){
                    guard let q=result else {return}
                    model.select(q);searching=false
                }.keyboardShortcut(.defaultAction).disabled(result==nil)
            }
        }.frame(width:310).padding(19)
        .onAppear {focused=true}
        .task(id:key){await lookup(key)}
    }
}
