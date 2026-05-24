import SwiftUI

@main
struct NetToolsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var theme = ThemeManager()
    @StateObject private var lang = LanguageManager()
    
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(theme).environmentObject(lang)
                .preferredColorScheme(theme.cs)
                .frame(minWidth: 920, minHeight: 620)
        }
        .defaultSize(width: 1100, height: 750)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 监听窗口创建完成后再设置全屏
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? NSWindow else { return }
            window.collectionBehavior = [.fullScreenPrimary, .managed, .fullScreenAuxiliary]
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum AppTheme: String, CaseIterable {
    case system, light, dark
    var label: String {
        switch self {
        case .system: "跟随系统"; case .light: "浅色"; case .dark: "深色"
        }
    }
}

final class ThemeManager: ObservableObject {
    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: "theme")
            applyAppearance()
        }
    }
    
    private func applyAppearance() {
        let appearance: NSAppearance?
        switch theme {
        case .system: appearance = nil
        case .light: appearance = NSAppearance(named: .aqua)
        case .dark: appearance = NSAppearance(named: .darkAqua)
        }
        NSApp.appearance = appearance
        for window in NSApp.windows {
            window.appearance = appearance
        }
    }
    
    init() {
        let saved = AppTheme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system
        theme = saved
        applyAppearance()
    }
    
    var cs: ColorScheme? {
        switch theme { case .system: nil; case .light: .light; case .dark: .dark }
    }
    var isDark: Bool {
        switch theme { case .system: NSApp.effectiveAppearance.name == .darkAqua; case .dark: true; case .light: false }
    }
    var bg: Color { isDark ? Color(hex:"1A1C20") : Color(hex:"F0F2F5") }
    var cardBg: Color { isDark ? Color(hex:"23262B") : Color(hex:"FFFFFF") }
    var cardBgHover: Color { isDark ? Color(hex:"282B31") : Color(hex:"FAFBFC") }
    var entryBg: Color { isDark ? Color(hex:"2A2D33") : Color(hex:"F7F8FA") }
    var border: Color { isDark ? Color(hex:"353940") : Color(hex:"E2E5EA") }
    var text: Color { isDark ? Color(hex:"E2E4E9") : Color(hex:"1E293B") }
    var textSub: Color { isDark ? Color(hex:"8B9099") : Color(hex:"64748B") }
    var textMuted: Color { isDark ? Color(hex:"5C6068") : Color(hex:"94A3B8") }
    var accent: Color { isDark ? Color(hex:"6C82E8") : Color(hex:"5B6FE6") }
    var accentHover: Color { isDark ? Color(hex:"8093ED") : Color(hex:"4A5CD4") }
    var accentLight: Color { isDark ? Color(hex:"1D2340") : Color(hex:"EEF1FD") }
    var accentGrad1: Color { isDark ? Color(hex:"6C82E8") : Color(hex:"5B6FE6") }
    var accentGrad2: Color { isDark ? Color(hex:"8B6CE8") : Color(hex:"7C5CE6") }
    var danger: Color { Color(hex:"E85555") }
    var dangerLight: Color { isDark ? Color(hex:"2D1F24") : Color(hex:"FEF2F2") }
    var success: Color { isDark ? Color(hex:"3DD68C") : Color(hex:"22C55E") }
    var warning: Color { isDark ? Color(hex:"F5B847") : Color(hex:"F59E0B") }
    var shadow: Color { Color.black.opacity(isDark ? 0.3 : 0.04) }
    var accentGrad: LinearGradient { LinearGradient(colors:[accentGrad1,accentGrad2],startPoint:.topLeading,endPoint:.bottomTrailing) }
    
    static let radius: CGFloat = 14; static let radiusSm: CGFloat = 10; static let radiusXs: CGFloat = 8
}

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: .alphanumerics.inverted)
        var n: UInt64 = 0; Scanner(string: h).scanHexInt64(&n)
        self.init(.sRGB, red:Double((n>>16)&0xFF)/255, green:Double((n>>8)&0xFF)/255, blue:Double(n&0xFF)/255)
    }
}

// MARK: - 语言系统

enum Language: String, CaseIterable {
    case zh, en
    var label: String { switch self { case .zh: "中文"; case .en: "English" } }
}

final class LanguageManager: ObservableObject {
    @Published var language: Language {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "appLanguage") }
    }
    init() { language = Language(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .zh }
    var loc: L10n { L10n(language) }
}

// MARK: - 本地化字符串

struct L10n {
    let l: Language
    init(_ l: Language) { self.l = l }
    
    // Tab names
    var tabScan: String { l == .zh ? "端口扫描" : "Port Scan" }
    var tabPing: String { "Ping" }
    var tabTCPing: String { "TCPing" }
    var tabTrace: String { l == .zh ? "路由追踪" : "Traceroute" }
    var tabIPScan: String { l == .zh ? "IP 扫描" : "IP Scan" }
    var tabSettings: String { l == .zh ? "设置" : "Settings" }
    var tabAbout: String { l == .zh ? "关于" : "About" }
    var tabLocal: String { l == .zh ? "本机信息" : "Local Info" }
    
    // Header
    var appTitle: String { l == .zh ? "网络管理工具" : "Net Tools" }
    var appSubtitle: String { l == .zh ? "端口扫描 · Ping · 路由追踪 · IP 探测" : "Port Scanner · Ping · Traceroute · IP Scanner" }
    
    // Port Scan
    var scanControl: String { l == .zh ? "扫描控制" : "Scan Control" }
    var targetIP: String { l == .zh ? "目标 IP" : "Target IP" }
    var portRange: String { l == .zh ? "端口范围" : "Port Range" }
    var threads: String { l == .zh ? "线程数" : "Threads" }
    var timeoutLabel: String { l == .zh ? "超时" : "Timeout" }
    var startScan: String { l == .zh ? "▶ 开始扫描" : "▶ Start Scan" }
    var stopScan: String { l == .zh ? "⏹ 停止" : "⏹ Stop" }
    var quickRange: String { l == .zh ? "快速范围：" : "Quick Range: " }
    var wellKnown: String { l == .zh ? "🔒 知名端口 (1-1024)" : "🔒 Well-Known (1-1024)" }
    var registered: String { l == .zh ? "📦 注册端口 (1024-49151)" : "📦 Registered (1024-49151)" }
    var allPorts: String { l == .zh ? "🌍 全部端口 (1-65535)" : "🌍 All Ports (1-65535)" }
    var scanning: String { l == .zh ? "扫描中" : "Scanning" }
    var ready: String { l == .zh ? "就绪 – 请输入目标 IP 地址并点击开始扫描" : "Ready – Enter target IP and click Start Scan" }
    var scanDone: String { l == .zh ? "扫描完成" : "Scan Complete" }
    var openPorts: String { l == .zh ? "开放端口" : "Open Ports" }
    var exportCSV: String { l == .zh ? "📊 导出 CSV" : "📊 Export CSV" }
    var exportTXT: String { l == .zh ? "📥 导出 TXT" : "📥 Export TXT" }
    var clear: String { l == .zh ? "🗑️ 清空" : "🗑️ Clear" }
    var colIP: String { "IP↑" }
    var colPort: String { l == .zh ? "端口↕" : "Port↕" }
    var colProtocol: String { l == .zh ? "协议↕" : "Proto↕" }
    var colService: String { l == .zh ? "服务↕" : "Service↕" }
    var colDesc: String { l == .zh ? "描述" : "Description" }
    var errEnterIP: String { l == .zh ? "请输入目标 IP 地址" : "Please enter target IP address" }
    var errPortRange: String { l == .zh ? "无效的端口范围" : "Invalid port range" }
    var multiIPHint: String { l == .zh ? "支持逗号分隔多 IP 或 CIDR 网段" : "Comma-separated IPs or CIDR subnet" }
    
    // Ping
    var pingTest: String { l == .zh ? "Ping 测试" : "Ping Test" }
    var pingTarget: String { l == .zh ? "目标主机" : "Target Host" }
    var pingCount: String { l == .zh ? "次数" : "Count" }
    var pingStart: String { l == .zh ? "▶ Ping" : "▶ Ping" }
    var pingHint: String { l == .zh ? "支持多行或逗号分隔，如 8.8.8.8, 1.1.1.1" : "Multi-line or comma-separated, e.g. 8.8.8.8, 1.1.1.1" }
    
    // TCPing
    var tcpingTest: String { l == .zh ? "TCPing 测试" : "TCPing Test" }
    var tcpingTarget: String { l == .zh ? "目标主机" : "Target Host" }
    var tcpingPort: String { l == .zh ? "端口" : "Port" }
    var tcpingCount: String { l == .zh ? "次数" : "Count" }
    var tcpingStart: String { l == .zh ? "▶ TCPing" : "▶ TCPing" }
    
    // Traceroute
    var traceTitle: String { l == .zh ? "路由追踪" : "Traceroute" }
    var traceTarget: String { l == .zh ? "目标主机" : "Target Host" }
    var traceMaxHops: String { l == .zh ? "最大跳数" : "Max Hops" }
    var traceStart: String { l == .zh ? "▶ 开始追踪" : "▶ Start Trace" }
    var traceStop: String { l == .zh ? "⏹ 停止" : "⏹ Stop" }
    var traceProgress: String { l == .zh ? "正在追踪" : "Tracing" }
    var traceHop: String { l == .zh ? "跳" : "Hop" }
    var traceIP: String { l == .zh ? "IP 地址" : "IP Address" }
    var traceLatency: String { l == .zh ? "延迟 (ms)" : "Latency (ms)" }
    var traceStatus: String { l == .zh ? "状态" : "Status" }
    var traceHint: String { l == .zh ? "输入目标主机并点击开始追踪" : "Enter target host and click Start Trace" }
    
    // IP Scan
    var ipscanTitle: String { l == .zh ? "IP 扫描" : "IP Scan" }
    var ipscanSubnet: String { l == .zh ? "子网" : "Subnet" }
    var ipscanStart: String { l == .zh ? "▶ 扫描" : "▶ Scan" }
    var ipscanAlive: String { l == .zh ? "存活:" : "Alive: " }
    var ipscanAliveLabel: String { l == .zh ? "✓ 存活" : "✓ Alive" }
    var ipscanOffline: String { l == .zh ? "✗ 离线" : "✗ Offline" }
    
    // Local Info
    var localTitle: String { l == .zh ? "本机网络信息" : "Local Network Info" }
    var localRefresh: String { l == .zh ? "🔄 刷新" : "🔄 Refresh" }
    var localHostname: String { l == .zh ? "🖥 主机名:" : "🖥 Hostname:" }
    var localOS: String { l == .zh ? "📋 系统:" : "📋 System:" }
    var localGateway: String { l == .zh ? "🚪 网关:" : "🚪 Gateway:" }
    var localPublicIP: String { l == .zh ? "🌍 公网 IP:" : "🌍 Public IP:" }
    var localDNS: String { l == .zh ? "📡 DNS:" : "📡 DNS:" }
    var localInterface: String { l == .zh ? "网络接口" : "Interface" }
    var localIPv4: String { "IPv4" }
    var localNetmask: String { l == .zh ? "子网掩码" : "Netmask" }
    var localMAC: String { "MAC" }
    var localStatus: String { l == .zh ? "状态" : "Status" }
    var localConnected: String { l == .zh ? "● 已连接" : "● Connected" }
    var localDisconnected: String { l == .zh ? "○ 未连接" : "○ Disconnected" }
    var localFetching: String { l == .zh ? "正在获取网络信息..." : "Fetching network info..." }
    var localNoInterface: String { l == .zh ? "未检测到网络接口" : "No network interfaces detected" }
    
    // Settings
    var settingsTitle: String { l == .zh ? "设置" : "Settings" }
    var settingsTheme: String { l == .zh ? "主题" : "Theme" }
    var settingsLanguage: String { l == .zh ? "语言" : "Language" }
    var themeSystem: String { l == .zh ? "跟随系统" : "System" }
    var themeLight: String { l == .zh ? "浅色" : "Light" }
    var themeDark: String { l == .zh ? "深色" : "Dark" }
    
    // About
    var aboutTitle: String { l == .zh ? "关于" : "About" }
    var aboutAuthor: String { l == .zh ? "👤 作者:" : "👤 Author:" }
    var aboutEmail: String { l == .zh ? "📧 邮箱:" : "📧 Email:" }
    var aboutVersion: String { l == .zh ? "📦 版本:" : "📦 Version:" }
    var aboutTech: String { l == .zh ? "🛠 技术栈:" : "🛠 Tech Stack:" }
    var aboutTechStack: String { "SwiftUI · Swift · macOS" }
    var aboutDisclaimer: String { l == .zh ? "声明" : "Disclaimer" }
    var aboutDisclaimer1: String { l == .zh ? "本工具仅供网络管理和诊断使用，请勿用于非法用途。" : "This tool is for network management and diagnostics only. Do not use for illegal purposes." }
    var aboutDisclaimer2: String { l == .zh ? "使用本工具进行端口扫描等操作时，请确保您拥有目标网络的合法授权。" : "Ensure you have proper authorization before scanning any target network." }
    var aboutDisclaimer3: String { l == .zh ? "作者不对因使用本工具而产生的任何直接或间接损失承担责任。" : "The author is not liable for any damages resulting from the use of this tool." }
}
