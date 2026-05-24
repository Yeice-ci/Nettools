import SwiftUI

enum Tab: String, CaseIterable {
    case scan, ping, tcping, trace, ipscan, settings, about, local
    var icon: String {
        switch self {
        case .scan:"⚙️";case .ping:"📡";case .tcping:"🔌";case .trace:"🗺️"
        case .ipscan:"🌐";case .settings:"⚙️";case .about:"ℹ️";case .local:"💻"
        }
    }
    func name(_ l: Language) -> String {
        let loc = L10n(l)
        switch self {
        case .scan: return loc.tabScan
        case .ping: return loc.tabPing
        case .tcping: return loc.tabTCPing
        case .trace: return loc.tabTrace
        case .ipscan: return loc.tabIPScan
        case .settings: return loc.tabSettings
        case .about: return loc.tabAbout
        case .local: return loc.tabLocal
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @State private var tab: Tab = .scan
    @StateObject private var scanVM = ScanViewModel()
    @StateObject private var pingVM = PingViewModel()
    @StateObject private var tcpingVM = TCPingViewModel()
    @StateObject private var traceVM = TracerouteViewModel()
    @StateObject private var ipscanVM = IPScanViewModel()
    
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(t.accentGrad).frame(height: 3)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    HeaderV()
                    TabBarV(tab: $tab).padding(.bottom, 16)
                    tabContent
                }
                .frame(maxWidth: 1100).padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 40)
            }
        }
        .background(t.bg)
    }
    
    @ViewBuilder var tabContent: some View {
        switch tab {
        case .scan: PortScanTab(vm: scanVM)
        case .ping: PingTab(vm: pingVM)
        case .tcping: TCPingTab(vm: tcpingVM)
        case .trace: TracerouteTab(vm: traceVM)
        case .ipscan: IPScanTab(vm: ipscanVM)
        case .local: LocalInfoTab()
        case .settings: SettingsTab()
        case .about: AboutTab()
        }
    }
}

struct HeaderV: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    var body: some View {
        HStack {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(
                        LinearGradient(colors:[t.accentGrad1,t.accentGrad2],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .frame(width:44,height:44).shadow(color:t.accent.opacity(0.3),radius:12,y:4)
                    if let iconURL = Bundle.main.url(forResource: "NetTools", withExtension: "icns"),
                       let iconImage = NSImage(contentsOf: iconURL) {
                        Image(nsImage: iconImage)
                            .resizable().scaledToFit().frame(width:28,height:28)
                    } else {
                        Image(systemName: "network")
                            .font(.system(size:20,weight:.medium)).foregroundColor(.white)
                    }
                }
                VStack(alignment:.leading,spacing:2) {
                    Text(lang.loc.appTitle).font(.system(size:22,weight:.bold)).foregroundColor(t.text)
                    Text(lang.loc.appSubtitle).font(.system(size:12)).foregroundColor(t.textMuted)
                }
            }
            Spacer()
        }.padding(.vertical, 20)
    }
}

struct TabBarV: View {
    @Binding var tab: Tab
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @State private var hover: Tab?
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases, id:\.self) { tb in
                Button { tab = tb } label: {
                    HStack(spacing: 6) {
                        Text(tb.icon).font(.system(size:13))
                        Text(tb.name(lang.language))
                    }
                    .font(.system(size:13,weight:.semibold))
                    .padding(.horizontal,16).padding(.vertical,10)
                    .frame(maxWidth:.infinity)
                    .contentShape(Rectangle())
                    .background(tab == tb ? AnyView(t.accentGrad) : AnyView(Color.clear))
                    .foregroundColor(tab == tb ? .white : t.textSub)
                    .cornerRadius(ThemeManager.radiusXs)
                }
                .buttonStyle(.plain)
                .shadow(color: tab == tb ? t.accent.opacity(0.25) : .clear, radius: 6, y: 2)
                .onHover { hover = $0 ? tb : nil }
                .scaleEffect(hover == tb && tab != tb ? 1.02 : 1)
                .animation(.easeInOut(duration:0.12), value: hover)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius:ThemeManager.radiusSm).fill(t.cardBg))
        .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusSm).stroke(t.border,lineWidth:1))
    }
}
