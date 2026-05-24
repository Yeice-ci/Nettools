import SwiftUI

// MARK: - Card (1:1 web .card)

struct Card<Content: View>: View {
    @EnvironmentObject var t: ThemeManager
    let icon: String; let title: String; @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment:.leading, spacing:0) {
            HStack(spacing:8) {
                Text(icon).font(.system(size:16)).foregroundColor(t.accent)
                Text(title).font(.system(size:14,weight:.semibold)).foregroundColor(t.text)
                Spacer()
            }.padding(.bottom,20)
            content()
        }
        .padding(24)
        .clipped()
        .background(RoundedRectangle(cornerRadius:ThemeManager.radius).fill(t.cardBg)
            .shadow(color:t.shadow, radius:8, y:2))
        .overlay(RoundedRectangle(cornerRadius:ThemeManager.radius).stroke(t.border,lineWidth:1))
        .padding(.bottom,16)
    }
}

// MARK: - Field (1:1 web .form-group)

struct Field<V: View>: View {
    @EnvironmentObject var t: ThemeManager
    let label: String; @ViewBuilder let content: () -> V
    var body: some View {
        VStack(alignment:.leading, spacing:6) {
            Text(label).font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
            content()
        }
    }
}

// MARK: - Text Input (1:1 web .form-input)

struct TxtField: View {
    @EnvironmentObject var t: ThemeManager
    let text: Binding<String>; let placeholder: String; var w: CGFloat? = nil
    var disabled: Bool = false
    var onSubmit: (() -> Void)? = nil
    var body: some View {
        TextField(placeholder, text: text).textFieldStyle(.plain)
            .font(.system(size:13,design:.monospaced)).foregroundColor(t.text)
            .padding(.horizontal,14).padding(.vertical,11)
            .frame(width: w)
            .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
            .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1.5))
            .disabled(disabled).opacity(disabled ? 0.6 : 1)
            .onSubmit { onSubmit?() }
    }
}

// MARK: - Number Field (1:1 web .port-range .form-input)

struct NumF: View {
    @EnvironmentObject var t: ThemeManager
    @Binding var text: String; let w: CGFloat; let range: ClosedRange<Int>
    var disabled: Bool = false
    var onSubmit: (() -> Void)? = nil
    init(_ text:Binding<String>, w:CGFloat=70, r:ClosedRange<Int>=1...65535, disabled:Bool=false, onSubmit: (() -> Void)? = nil) {
        _text=text;self.w=w;self.range=r;self.disabled=disabled;self.onSubmit=onSubmit
    }
    var body: some View {
        TextField("", text:$text).textFieldStyle(.plain)
            .font(.system(size:13,design:.monospaced)).foregroundColor(t.text)
            .multilineTextAlignment(.center).frame(width:w)
            .padding(.horizontal,14).padding(.vertical,11)
            .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
            .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1.5))
            .disabled(disabled).opacity(disabled ? 0.6 : 1)
            .onChange(of:text) { _,v in if let n=Int(v), !range.contains(n) { text="" } }
            .onSubmit { onSubmit?() }
    }
}

// MARK: - Button (1:1 web .btn)

struct Btn: View {
    @EnvironmentObject var t: ThemeManager
    enum S { case primary, danger, ghost }
    let title: String; let style: S; let action: () -> Void
    var sm: Bool = false; var disabled: Bool = false
    @State private var hover = false
    
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: sm ? 12 : 14, weight: sm ? .medium : .semibold))
                .padding(.horizontal, sm ? 14 : 22).padding(.vertical, sm ? 7 : 11)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).background(bg).foregroundColor(fg)
        .cornerRadius(ThemeManager.radiusXs).overlay(border)
        .shadow(color: style == .primary ? t.accent.opacity(0.25) : .clear, radius: 8, y: 2)
        .disabled(disabled).opacity(disabled ? (style == .danger || style == .ghost ? 0.4 : 0.5) : 1)
        .scaleEffect(hover && !disabled ? 0.97 : 1)
        .onHover { hover = $0 }
        .animation(.easeInOut(duration:0.12), value: hover)
    }
    
    @ViewBuilder var bg: some View {
        switch style {
        case .primary:
            if disabled { t.accentGrad1.opacity(0.5) }
            else { LinearGradient(colors:[t.accentGrad1,t.accentGrad2],startPoint:.topLeading,endPoint:.bottomTrailing) }
        case .danger: hover && !disabled ? t.dangerLight : t.cardBg
        case .ghost: hover && !disabled ? t.cardBgHover : t.cardBg
        }
    }
    
    var fg: Color {
        switch style {
        case .primary: .white
        case .danger: t.danger
        case .ghost: hover && !disabled ? t.text : t.textSub
        }
    }
    
    @ViewBuilder var border: some View {
        switch style {
        case .primary: EmptyView()
        case .danger: RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(hover && !disabled ? t.danger : t.border, lineWidth:1.5)
        case .ghost: RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(hover && !disabled ? t.textMuted : t.border, lineWidth:1.5)
        }
    }
}

// MARK: - Preset Button (1:1 web .preset-btn)

struct PresetBtn: View {
    @EnvironmentObject var t: ThemeManager
    let title: String; let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size:12,weight:.medium))
                .padding(.horizontal,14).padding(.vertical,6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(hover ? t.accent : t.textSub)
        .background(RoundedRectangle(cornerRadius:20).fill(hover ? t.accentLight : t.cardBg))
        .overlay(RoundedRectangle(cornerRadius:20).stroke(hover ? t.accent : t.border, lineWidth:1.5))
        .onHover { hover = $0 }.animation(.easeInOut(duration:0.15), value: hover)
    }
}

// MARK: - Progress Bar (1:1 web .progress-section)

struct ProgressV: View {
    @EnvironmentObject var t: ThemeManager
    let scanned: Int; let total: Int; let running: Bool
    let info: String; let status: String
    var pct: Double { total > 0 ? Double(scanned)/Double(total)*100 : 0 }
    
    var body: some View {
        VStack(spacing:8) {
            HStack {
                Text(info).font(.system(size:12)).foregroundColor(t.textSub)
                Spacer()
                Text(status).font(.system(size:12,weight:.semibold)).foregroundColor(t.accent)
            }
            GeometryReader { g in
                ZStack(alignment:.leading) {
                    RoundedRectangle(cornerRadius:4).fill(t.entryBg).frame(height:8)
                    RoundedRectangle(cornerRadius:4).fill(
                        LinearGradient(colors:[t.accentGrad1,t.accentGrad2],startPoint:.leading,endPoint:.trailing))
                    .frame(width: min(CGFloat(pct)/100*g.size.width, g.size.width), height:8)
                    .animation(.easeInOut(duration:0.3), value: pct)
                    // Shimmer overlay when running
                    if running {
                        RoundedRectangle(cornerRadius:4)
                            .fill(LinearGradient(colors:[.clear,.white.opacity(0.25),.clear],startPoint:.leading,endPoint:.trailing))
                            .frame(width: min(CGFloat(pct)/100*g.size.width, g.size.width), height:8)
                    }
                }
            }.frame(height:8)
        }.padding(.top,18)
    }
}

// MARK: - Empty State (1:1 web .empty-state)

struct EmptyV: View {
    @EnvironmentObject var t: ThemeManager
    let icon: String; let text: String
    var body: some View {
        VStack(spacing:12) {
            Text(icon).font(.system(size:48)).opacity(0.6)
            Text(text).font(.system(size:14,weight:.medium)).foregroundColor(t.textMuted)
        }.frame(maxWidth:.infinity).padding(.vertical,48)
    }
}

// MARK: - Stats Row (1:1 web .tool-stats)

struct StatsRow: View {
    @EnvironmentObject var t: ThemeManager
    let items: [(String, String, Color)]
    // (prefix, value, valueColor)
    var body: some View {
        HStack(spacing:16) {
            ForEach(items.indices, id:\.self) { i in
                HStack(spacing:6) {
                    Text(items[i].0).foregroundColor(t.textSub)
                    Text(items[i].1).fontWeight(.bold).foregroundColor(items[i].2)
                }.font(.system(size:13,design:.monospaced))
            }
        }
        .padding(12).background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
    }
}

// MARK: - Table (1:1 web table)

struct TableV<Item: Identifiable>: View {
    @EnvironmentObject var t: ThemeManager
    let items: [Item]
    let cols: [(String, CGFloat)]  // (header, width)
    let row: (Item) -> [(String, Color)]  // (text, color) per column
    
    var body: some View {
        ScrollView {
            LazyVStack(spacing:0) {
                // Sticky header
                HStack(spacing:0) {
                    ForEach(cols.indices, id:\.self) { i in
                        Text(cols[i].0).frame(width:cols[i].1,alignment:.leading)
                    }
                }
                .font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
                .padding(.horizontal,16).padding(.vertical,12)
                .background(t.entryBg)
                .overlay(alignment:.bottom){ Rectangle().fill(t.border).frame(height:2) }
                
                ForEach(items) { item in
                    let cells = row(item)
                    HStack(spacing:0) {
                        ForEach(cells.indices, id:\.self) { i in
                            Text(cells[i].0)
                                .font(.system(size:13,design: i<2 ? .monospaced : .default))
                                .foregroundColor(cells[i].1)
                                .frame(width:cols[i].1,alignment:.leading).lineLimit(1)
                        }
                    }
                    .padding(.horizontal,16).padding(.vertical,10)
                    .background(i(item) % 2 == 0 ? Color.clear : t.cardBgHover.opacity(0.4))
                    .overlay(alignment:.bottom){
                        if item.id != items.last?.id { Rectangle().fill(t.border).frame(height:1).padding(.leading,16) }
                    }
                }
            }
        }
        .frame(maxHeight:420)
        .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.cardBg))
        .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1))
    }
    
    func i(_ item: Item) -> Int { items.firstIndex(where: { $0.id == item.id }) ?? 0 }
}

// MARK: - Result Count Badge (1:1 web .result-count)

struct CountBadge: View {
    @EnvironmentObject var t: ThemeManager
    let count: Int
    var body: some View {
        Text("\(count)")
            .font(.system(size:12,weight:.semibold)).foregroundColor(t.accent)
            .padding(.horizontal,10).padding(.vertical,2)
            .background(RoundedRectangle(cornerRadius:12).fill(t.accentLight))
    }
}

// MARK: - Custom Segmented Control (纯 SwiftUI，即时响应主题切换)

struct CustomSegmented<T: Hashable>: View {
    @EnvironmentObject var t: ThemeManager
    let options: [(String, T)]
    @Binding var selection: T
    var disabled = false
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                let selected = selection == opt.1
                Button(action: { selection = opt.1 }) {
                    Text(opt.0)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(selected ? .white : t.text)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selected ? t.accent : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(disabled)
            }
        }
        .padding(3)
        .opacity(disabled ? 0.5 : 1)
        .background(RoundedRectangle(cornerRadius: 8).fill(t.entryBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.border, lineWidth: 1))
    }
}

// MARK: - Custom Menu Picker (纯 SwiftUI 下拉菜单，即时响应主题)

struct CustomMenuPicker<T: Hashable>: View {
    @EnvironmentObject var t: ThemeManager
    let options: [(String, T)]
    @Binding var selection: T
    var disabled = false
    @State private var expanded = false
    
    private var currentLabel: String {
        options.first(where: { $0.1 == selection })?.0 ?? options.first?.0 ?? ""
    }
    
    var body: some View {
        Button(action: { if !disabled { expanded.toggle() } }) {
            HStack(spacing: 4) {
                Text(currentLabel)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(disabled ? t.textMuted : t.text)
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9))
                    .foregroundColor(t.textSub)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(t.entryBg))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(t.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .overlay(alignment: .topLeading) {
            if expanded {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                            Button(action: {
                                selection = opt.1
                                expanded = false
                            }) {
                                Text(opt.0)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(selection == opt.1 ? t.accent : t.text)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(selection == opt.1 ? t.accentLight : t.cardBg)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 85)
                .background(RoundedRectangle(cornerRadius: 6).fill(t.cardBg))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(t.border, lineWidth: 1))
                .shadow(color: t.shadow, radius: 8, y: 4)
                .fixedSize()
                .offset(y: 28)
            }
        }
        .onChange(of: t.theme) { expanded = false }
    }
}
