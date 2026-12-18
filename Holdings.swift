import SwiftUI

private struct FieldRow<Content:View>:View {
    let title:String
    let content:Content
    init(_ title:String,@ViewBuilder content:()->Content){
        self.title=title
        self.content=content()
    }
    var body:some View {
        HStack {
            Text(title)
            Spacer()
            content.accessibilityLabel(title)
        }
    }
}

private let displayDate=fmt("yyyy-MM-dd")

struct Editor: View {
    @ObservedObject var model: Feed
    @Binding var editing: Bool
    @Stored private var page: Page = .overview

    private enum Page {
        case overview, purchase(Int?), fees
    }

    var body: some View {
        Group {
            switch page {
            case .overview: overview
            case .purchase(let i):
                PurchaseForm(model:model, index:i) { page = .overview }
            case .fees:
                FeeForm(model:model, settings:model.settings) { page = .overview }
            }
        }
        .frame(width:390)
        .padding(20)
        .environment(\.locale,Locale(identifier:"zh_CN"))
        .environment(\.timeZone,model.security.isUS ? USSession.zone:shanghai)
    }

    private func statistic(_ label:String, _ value:String) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.system(size:18,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.65)
        }
    }

    private var summary: some View {
        let p=Position(lots:model.lots)
        let cost=p.shares>0 ? p.cost.map { show($0/Decimal(p.shares),3) } : nil
        let value=model.quote.flatMap { q -> String? in
            guard !model.failed, model.status != "行情过期", p.amounts(at:q) != nil else {return nil}
            return show(cents(q.last*Decimal(p.shares)))
        }
        return VStack(alignment:.leading,spacing:13) {
            HStack(spacing:8) {
                Text(model.name).font(.headline).lineLimit(1)
                Text(model.security.id).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                statistic(model.security.isFund ? "持仓份额":"持仓股数",show(Decimal(p.shares),0))
                Spacer()
                statistic("含费成本价",cost ?? "—")
                Spacer()
                statistic("总市值（"+model.security.currency+"）",p.shares==0 ? "0.00" : value ?? "—")
            }
        }
        .padding(15)
        .background(Color.accentColor.opacity(0.085),in:RoundedRectangle(cornerRadius:14))
    }

    private func columns(_ date:String, _ price:String, _ qty:String, _ amount:String, header:Bool=false) -> some View {
        HStack(spacing:0) {
            Text(date).frame(width:95,alignment:.leading)
            Text(price).frame(width:64,alignment:.trailing)
            Text(qty).frame(width:73,alignment:.trailing)
            Text(amount).frame(width:111,alignment:.trailing)
            Image(systemName:"chevron.right").font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary).frame(width:19,alignment:.trailing).opacity(header ? 0:1)
        }
        .font(header ? .callout:.body)
        .foregroundStyle(header ? Color.secondary:Color.primary)
        .lineLimit(1).minimumScaleFactor(0.65)
        .padding(.horizontal,14)
    }

    private var records:some View {
        let lots=model.lots
        let indices=lots.indices.sorted { lots[$0].date == lots[$1].date ? $0>$1 : lots[$0].date>lots[$1].date }
        return VStack(spacing:0) {
            columns("买入日期","成交价",model.security.isFund ? "份额":"股数","成交金额",header:true).frame(height:34)
            Divider()
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(indices,id:\.self) { i in
                        let lot=lots[i]
                        let date=ymd.date(from:String(lot.date)).map {displayDate.string(from:$0)} ?? "—"
                        Button {
                            page = .purchase(i)
                        } label:{
                            columns(date,show(lot.price,model.security.isUS ? 4:model.security.digits),show(Decimal(lot.shares),0),show(lot.gross))
                                .frame(height:39).contentShape(Rectangle())
                        }
                        .buttonStyle(RecordStyle())
                        .help("编辑这笔买入记录")
                        if i != indices.last { Divider().padding(.horizontal,14) }
                    }
                }
            }.frame(height:CGFloat(min(6,lots.count))*40)
        }
        .background(.background,in:RoundedRectangle(cornerRadius:13))
        .clipShape(RoundedRectangle(cornerRadius:13))
    }

    private var overview:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:12) {
                Text("当前持仓").font(.system(size:17,weight:.semibold))
                Spacer()
                Button(model.security.isFund && model.security != .original ? "交易设置":"手续费"){ page = .fees }.buttonStyle(.plain).foregroundStyle(.secondary)
                Button("完成"){ editing=false }.keyboardShortcut(.cancelAction)
            }
            summary
            HStack {
                Text("买入记录").font(.headline)
                Text("\(model.lots.count) 笔").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button { page = .purchase(nil) } label: { Label("新增买入",systemImage:"plus") }
                    .buttonStyle(.borderedProminent)
            }
            if model.lots.isEmpty {
                Text("暂无持仓").foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:65)
            } else {
                records
            }
        }
    }
}

private struct RecordStyle:ButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        Highlight(content:configuration.label,pressed:configuration.isPressed)
    }
    private struct Highlight:View {
        let content:ButtonStyleConfiguration.Label
        let pressed:Bool
        @Stored private var hovered=false
        var body:some View {
            content.background(Color.accentColor.opacity(pressed ? 0.16:hovered ? 0.08:0))
                .onHover {hovered=$0}
        }
    }
}

private struct PurchaseForm:View {
    @ObservedObject var model:Feed
    let index:Int?
    let back:()->Void
    @Stored private var date:Date
    @Stored private var price:String
    @Stored private var shares:String
    @Stored private var actual:String
    @Stored private var showFee:Bool
    @Stored private var removing=false
    @Stored private var error=""

    init(model:Feed,index:Int?,back:@escaping ()->Void) {
        self.model=model
        self.index=index
        self.back=back
        let lot=index.map {model.lots[$0]}
        let security=model.security
        var recent=security.tradeDate(Date())
        while !security.validDay(recent) {recent=recent.addingTimeInterval(-86400)}
        _date=Stored(initialValue:lot.flatMap{security.dateFormat.date(from:String($0.date))} ?? recent)
        _price=Stored(initialValue:lot.map{ $0.price == Decimal(string:show($0.price,model.security.digits)) && $0.price<1000 ? show($0.price,model.security.digits) : $0.price.description } ?? "")
        _shares=Stored(initialValue:lot.map{String($0.shares)} ?? "")
        _actual=Stored(initialValue:lot?.actualFee?.description ?? "")
        _showFee=Stored(initialValue:lot?.actualFee != nil)
    }

    private var total:Decimal? {
        guard let p=number(price),p>0,p<=model.security.maxPurchasePrice,let qty=Int(shares),qty>0,qty<=1000000000 else {return nil}
        return cents(p*Decimal(qty))
    }

    private func commit(delete:Bool=false) {
        do {
            var line:String?
            if !delete {
                guard model.security.validDay(date) else {throw Problem("请选择实际成交的交易日。")}
                guard let amount=total,amount>0 else {throw Problem("请填写有效的成交价和正整数数量。")}
                if !actual.isEmpty {
                    guard let fee=number(actual),cents(fee)==fee else {throw Problem("手续费请精确到分。")}
                }
                line="\(model.security.dateFormat.string(from:date)) \(price) \(shares)" + (actual.isEmpty ? "" : " "+actual)
            }
            try model.apply(model.settings.changing(model.lots,index:index,entry:line))
            back()
        } catch {self.error=error.localizedDescription}
    }

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(index==nil ? "新增买入":"编辑买入").font(.system(size:17,weight:.semibold))
            VStack(spacing:12) {
                FieldRow(model.security.isUS ? "美东交易日":"买入日期") {
                    DatePicker("买入日期",selection:$date,in:...model.security.tradeDate(Date()),displayedComponents:.date)
                        .labelsHidden().datePickerStyle(.field)
                }
                Divider()
                FieldRow("成交价（"+model.security.currency+"）") {
                    TextField("输入单价",text:$price).multilineTextAlignment(.trailing).frame(width:150)
                }
                FieldRow((index==nil ? "买入数量":"剩余数量")+"（"+model.security.unit+"）") {
                    TextField("输入数量",text:$shares).multilineTextAlignment(.trailing).frame(width:150)
                }
                Divider()
                FieldRow("成交金额") {
                    Text(total.map{model.security.currencySign+show($0)} ?? "—").font(.headline).foregroundStyle(.primary)
                }
            }.padding(15).background(.background,in:RoundedRectangle(cornerRadius:14))
            DisclosureGroup("实扣买入费（选填）",isExpanded:$showFee) {
                TextField("留空自动估算，单位"+model.security.currency,text:$actual).padding(.top,5)
            }.font(.callout).foregroundStyle(.secondary)
            if !error.isEmpty { Text(error).foregroundStyle(.red).font(.callout) }
            if removing {
                HStack {
                    Text("从持仓中移除这笔记录？")
                    Spacer()
                    Button("返回"){removing=false}.keyboardShortcut(.cancelAction)
                    Button("确认移除",role:.destructive){commit(delete:true)}
                }
            } else {
                HStack {
                    if index != nil {
                        Button("移除记录",role:.destructive){removing=true}.buttonStyle(.plain).foregroundStyle(.red)
                    }
                    Spacer()
                    Button("取消"){back()}.keyboardShortcut(.cancelAction)
                    Button("保存"){commit()}.keyboardShortcut(.defaultAction)
                }
            }
        }.textFieldStyle(.roundedBorder)
    }
}

private struct FeeForm:View {
    @ObservedObject var model:Feed
    @Stored var settings:Settings
    let back:()->Void
    @Stored private var error=""
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(model.security.isFund && model.security != .original ? "交易设置":"手续费").font(.system(size:17,weight:.semibold))
            FieldRow("每笔\(settings.rate.isEmpty ? "估算":"最低")（\(model.security.currency)）") {
                TextField(model.security.isUS ? "0.00":"5.00",text:$settings.minimum).frame(width:120)
            }
            FieldRow(model.security.isUS ? "每万美元佣金（选填）":"每万元佣金（选填）") {
                TextField("按券商约定",text:$settings.rate).frame(width:120)
            }
            if model.security.isFund && model.security != .original {
                Toggle("支持当日买卖（T+0）",isOn:Binding(get:{settings.sameDay ?? false},set:{settings.sameDay=$0}))
                Text("仅在确认该 ETF 支持当日卖出时开启。").font(.callout).foregroundStyle(.secondary)
            }
            if model.security.isUS {
                Text("美元计价，留空按零费用估算。按全部持仓计算，不判断实际可卖数量。").font(.callout).foregroundStyle(.secondary)
            } else if !model.security.isFund {
                Text("另估算双向过户费 0.01‰ 和卖出印花税 0.5‰。").font(.callout).foregroundStyle(.secondary)
            }
            Text("已填写的实扣买入费优先使用。卖出按一笔估算。")
                .font(.callout).foregroundStyle(.secondary)
            if !error.isEmpty {Text(error).foregroundStyle(.red)}
            HStack {
                Spacer()
                Button("取消"){back()}.keyboardShortcut(.cancelAction)
                Button("保存"){
                    do {try model.apply(settings);back()} catch {self.error=error.localizedDescription}
                }.keyboardShortcut(.defaultAction)
            }
        }.textFieldStyle(.roundedBorder)
    }
}
