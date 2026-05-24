import SwiftUI
import AppKit

// MARK: - Scan ViewModel (跨 Tab 持久化)

class ScanViewModel: ObservableObject {
    @Published var ip = ""
    @Published var sp = "1"; @Published var ep = "65535"
    @Published var th = "300"; @Published var to = 0.2
    @Published var run = false
    @Published var scanned = 0; @Published var total = 0
    @Published var cur = ""
    @Published var err: String?
    @Published var results: [ScanResultItem] = []
    
    struct ScanResultItem: Identifiable {
        let id = UUID()
        let ip: String; let port: Int; let svc: String; let desc: String
    }
    
    func startScan(_ loc: L10n) {
        guard !ip.isEmpty else { err = loc.errEnterIP; return }
        guard let s = Int(sp), let e = Int(ep), s <= e else { err = loc.errPortRange; return }
        let tt = Int(th) ?? 300
        run = true; err = nil; results = []; scanned = 0; total = e - s + 1; cur = ip
        NetTools.scanPorts(target: ip, startPort: s, endPort: e, threads: tt, timeout: to,
            onProgress: { [weak self] s, _ in
                DispatchQueue.main.async { self?.scanned = s }
            },
            onResult: { [weak self] r in
                DispatchQueue.main.async {
                    self?.results.append(ScanResultItem(ip: r.ip, port: r.port, svc: r.service, desc: r.description))
                }
            },
            completion: { [weak self] in
                DispatchQueue.main.async { self?.run = false }
            })
    }
    
    func stopScan() { NetTools.cancelScan() }
    func clearResults() { results = []; scanned = 0; total = 0 }
    
    func csvString() -> String {
        var s = "IP,Port,Service,Description\n"
        for r in results {
            s += "\(r.ip),\(r.port),\(r.svc),\"\(r.desc)\"\n"
        }
        return s
    }
    
    func txtString() -> String {
        var s = "IP\tPort\tService\tDescription\n"
        for r in results {
            s += "\(r.ip)\t\(r.port)\t\(r.svc)\t\(r.desc)\n"
        }
        return s
    }
}

// MARK: - Ping ViewModel

class PingViewModel: ObservableObject {
    @Published var hosts = ""
    @Published var cnt = "4"
    @Published var ld = false
    @Published var results: [NetTools.PingResult] = []
    @Published var err: String?
    @Published var liveHops: [LiveHop] = []
    @Published var liveHeader: (sourceIP: String, host: String, resolvedIP: String)?
    
    struct LiveHop: Identifiable {
        let id = UUID(); let seq: Int; let rtt: Double?; let status: String
        let fromIP: String; let ttl: Int; let bytes: Int
        let target: String  // 探测时的目标
    }
    
    func doPing() {
        guard !hosts.isEmpty else { return }; ld = true; err = nil; results = []; liveHops = []; liveHeader = nil
        let hl = hosts.components(separatedBy: CharacterSet(charactersIn: ",\n")).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}
        let c = Int(cnt) ?? 2
        // 取第一个 host 做实时显示
        guard let h = hl.first else { return }
        NetTools.pingLive(h, count: c, onResult: { [weak self] hop in
            guard let self = self else { return }
            if hop.status.hasPrefix("header:") {
                let parts = hop.status.components(separatedBy: ":")
                if parts.count >= 3 {
                    self.liveHeader = (sourceIP: parts[1], host: parts[2], resolvedIP: "")
                }
                return
            }
            // 非 header 全部追加，不做过滤
            let parts = hop.status.components(separatedBy: ":")
            let ok = parts[0] == "ok"
            let fromIP = parts.count >= 2 && ok ? parts[1] : ""
            let ttl = parts.count >= 3 && ok ? Int(parts[2]) ?? 0 : 0
            let bytes = parts.count >= 4 && ok ? Int(parts[3]) ?? 0 : 0
            self.liveHops.append(LiveHop(seq: hop.seq, rtt: hop.rtt, status: ok ? "ok" : "timeout",
                fromIP: fromIP, ttl: ttl, bytes: bytes, target: h))
        }, completion: { [weak self] in
            guard let self = self else { return }
            let rtts = self.liveHops.compactMap { $0.rtt }
            let received = self.liveHops.filter { $0.status == "ok" }.count
            let result = NetTools.PingResult(
                host: h, sourceIP: self.liveHeader?.sourceIP ?? "",
                resolvedIP: self.liveHeader?.host ?? h,
                sent: self.liveHops.count, received: received,
                lost: self.liveHops.count - received,
                minRTT: rtts.min(), avgRTT: rtts.isEmpty ? nil : rtts.reduce(0,+) / Double(rtts.count),
                maxRTT: rtts.max(), hops: []
            )
            self.results = [result]
            self.ld = false
        })
    }
}

// MARK: - TCPing ViewModel

class TCPingViewModel: ObservableObject {
    @Published var host = ""
    @Published var port = "80"
    @Published var cnt = "4"
    @Published var ld = false
    @Published var res: NetTools.TCPingResult?
    @Published var err: String?
    @Published var liveHops: [PingViewModel.LiveHop] = []
    @Published var liveHeader: (sourceIP: String, host: String, port: String, resolvedIP: String)?
    
    func doPing() {
        guard !host.isEmpty else { return }; ld = true; err = nil; res = nil; liveHops = []; liveHeader = nil
        let p = Int(port) ?? 80; let c = Int(cnt) ?? 4
        NetTools.tcpingLive(host, port: p, count: c, onResult: { [weak self] hop in
            guard let self = self else { return }
            if hop.status.hasPrefix("header:") {
                let parts = hop.status.components(separatedBy: ":")
                if parts.count >= 6 {
                    self.liveHeader = (sourceIP: parts[1], host: parts[2], port: parts[3], resolvedIP: parts[4])
                }
            } else {
                let ok = hop.status == "ok"
                self.liveHops.append(PingViewModel.LiveHop(seq: hop.seq, rtt: hop.rtt,
                    status: ok ? "ok" : "timeout", fromIP: "", ttl: 0, bytes: 0,
                    target: "\(self.host):\(self.port)"))
            }
        }, completion: { [weak self] in
            guard let self = self else { return }
            let rtts = self.liveHops.compactMap { $0.rtt }
            self.res = NetTools.TCPingResult(
                host: self.host, port: p, sourceIP: self.liveHeader?.sourceIP ?? "",
                resolvedIP: self.liveHeader?.resolvedIP ?? self.host,
                sent: c, received: self.liveHops.filter { $0.status == "ok" }.count,
                lost: self.liveHops.filter { $0.status != "ok" }.count,
                minRTT: rtts.min(), avgRTT: rtts.isEmpty ? nil : rtts.reduce(0,+) / Double(rtts.count),
                maxRTT: rtts.max(), hops: []
            )
            self.ld = false
        })
    }
}

// MARK: - Traceroute ViewModel

class TracerouteViewModel: ObservableObject {
    @Published var host = ""
    @Published var mh = "30"
    @Published var run = false
    @Published var hops: [NetTools.TraceHop] = []
    @Published var err: String?
    private var traceId = UUID()
    
    func doTrace() {
        guard !host.isEmpty else { return }
        let id = UUID(); traceId = id
        run = true; err = nil; hops = []
        NetTools.traceroute(host, maxHops: Int(mh) ?? 30, onHop: { [weak self] hop in
            guard let self = self, self.traceId == id, self.run else { return }
            self.hops.append(hop)
        }, completion: { [weak self] in
            guard let self = self, self.traceId == id else { return }
            self.run = false
        })
    }
    
    func stopTrace() { run = false; traceId = UUID(); NetTools.cancelTraceroute() }
}

// MARK: - IP Scan ViewModel

class IPScanViewModel: ObservableObject {
    @Published var subnet = ""
    @Published var ld = false
    @Published var scanned = 0
    @Published var total = 0
    @Published var items: [IS] = []
    
    struct IS: Identifiable { let id = UUID(); let ip: String; let alive: Bool; let rtt: Double? }
    
    func doScan() {
        guard !subnet.isEmpty else { return }; ld = true; items = []; scanned = 0
        let p = subnet.components(separatedBy: "/")
        guard p.count == 2, let base = p.first, let mask = Int(p.last ?? "24") else { ld = false; return }
        let bp = base.components(separatedBy: ".")
        guard bp.count == 4, let b3 = Int(bp[2]), let b4 = Int(bp[3]) else { ld = false; return }
        let maxH = min(Int(pow(2.0, Double(32 - mask))) - 2, 254)
        total = maxH
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            guard let self = self else { return }
            let g = DispatchGroup(); let l = NSLock(); var its: [IS] = []
            for i in 0..<maxH {
                let ip = "\(bp[0]).\(bp[1]).\(b3).\(b4 + i)"; g.enter()
                DispatchQueue.global(qos:.utility).async {
                    let result = NetTools.ping(ip, count: 1, timeout: 0.5)
                    let ok = result.received > 0
                    let rtt = result.avgRTT
                    l.lock(); its.append(IS(ip: ip, alive: ok, rtt: rtt)); l.unlock()
                    DispatchQueue.main.async { self.scanned += 1 }
                    g.leave()
                }
            }
            g.wait(); its.sort { a, b in if a.alive == b.alive { return a.ip.compare(b.ip, options: .numeric) == .orderedAscending }; return a.alive }
            DispatchQueue.main.async { self.items = its; self.ld = false }
        }
    }
    
    func stopScan() { ld = false }
    
    func csvString() -> String {
        var s = "IP,Status,RTT(ms)\n"
        for it in items {
            s += "\(it.ip),\(it.alive ? "Alive" : "Offline"),\(it.rtt.map{String(format:"%.1f",$0)} ?? "-")\n"
        }
        return s
    }
    
    func txtString() -> String {
        var s = ""
        for it in items {
            s += "\(it.ip)\t\(it.alive ? "Alive" : "Offline")\t\(it.rtt.map{String(format:"%.1f ms",$0)} ?? "-")\n"
        }
        return s
    }
    
    func clearResults() { items = []; scanned = 0; total = 0 }
}

// MARK: - Port Scan

struct PortScanTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @ObservedObject var vm: ScanViewModel
    
    var body: some View {
        let loc = lang.loc
        Card(icon:"⚙️", title:loc.scanControl) {
            HStack(alignment:.bottom, spacing:16) {
                Field(label:loc.targetIP) { TxtField(text:$vm.ip, placeholder:loc.multiIPHint, w:240, onSubmit: { vm.startScan(lang.loc) }).disabled(vm.run) }
                Field(label:loc.portRange) {
                    HStack(spacing:8) { NumF($vm.sp,w:70,r:1...65535,disabled:vm.run)
                        Text("—").foregroundColor(t.textMuted).font(.system(size:16,weight:.bold))
                        NumF($vm.ep,w:80,r:1...65535,disabled:vm.run) }
                }
                Field(label:loc.threads) { NumF($vm.th,w:60,r:10...1000,disabled:vm.run) }
                Field(label:loc.timeoutLabel) {
                    HStack(spacing:8) {
                        CustomMenuPicker(options: [
                            ("0.1s", 0.1), ("0.2s", 0.2), ("0.5s", 0.5), ("1.0s", 1.0), ("2.0s", 2.0)
                        ], selection: $vm.to, disabled: vm.run).frame(width: 85)
                        Btn(title:loc.startScan, style:.primary, action:{vm.startScan(lang.loc)}, disabled:vm.run)
                        Btn(title:loc.stopScan, style:.danger, action:{vm.stopScan()}, disabled:!vm.run)
                    }
                }
            }
            // Presets
            HStack(spacing:8) {
                Text(loc.quickRange).font(.system(size:12)).foregroundColor(t.textMuted)
                PresetBtn(title:loc.wellKnown, action:{vm.sp="1";vm.ep="1024"})
                PresetBtn(title:loc.registered, action:{vm.sp="1024";vm.ep="49151"})
                PresetBtn(title:loc.allPorts, action:{vm.sp="1";vm.ep="65535"})
            }.padding(.top,16).overlay(alignment:.top){ Divider().padding(.top,8) }
            
            ProgressV(scanned:vm.scanned,total:vm.total,running:vm.run,
                      info:"\(vm.cur.isEmpty ? "-" : vm.cur) : \(vm.sp)–\(vm.ep)",
                      status:vm.run ? "\(loc.scanning) \(vm.scanned)/\(vm.total)" : (vm.results.isEmpty ? loc.ready : loc.scanDone))
            if let e=vm.err { Text("⚠ \(e)").font(.system(size:13)).foregroundColor(t.danger).padding(.top,12) }
        }
        
        Card(icon:"📋", title:loc.openPorts) {
            if !vm.results.isEmpty {
                HStack {
                    Text(loc.openPorts).font(.system(size:14,weight:.semibold)).foregroundColor(t.text)
                    CountBadge(count:vm.results.count)
                    Spacer()
                    Btn(title:loc.exportCSV, style:.ghost, action:{ exportCSV() }, sm:true, disabled:vm.results.isEmpty)
                    Btn(title:loc.exportTXT, style:.ghost, action:{ exportTXT() }, sm:true, disabled:vm.results.isEmpty)
                    Btn(title:loc.clear, style:.ghost, action:{vm.clearResults()}, sm:true, disabled:vm.results.isEmpty)
                }.padding(.bottom,16)
                
                ScrollView {
                    LazyVStack(spacing:0) {
                        HStack(spacing:0) {
                            Text(loc.colIP).frame(width:140,alignment:.leading)
                            Text(loc.colPort).frame(width:80,alignment:.leading)
                            Text(loc.colProtocol).frame(width:70,alignment:.leading)
                            Text(loc.colService).frame(width:140,alignment:.leading)
                            Text(loc.colDesc).frame(maxWidth:.infinity,alignment:.leading)
                        }
                        .font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
                        .padding(.horizontal,16).padding(.vertical,12)
                        .background(t.entryBg).overlay(alignment:.bottom){ Rectangle().fill(t.border).frame(height:2) }
                        
                        ForEach(Array(vm.results.enumerated()), id:\.element.id) { i, r in
                            HStack(spacing:0) {
                                Text(r.ip).font(.system(size:13,weight:.semibold,design:.monospaced)).foregroundColor(t.accent).frame(width:140,alignment:.leading)
                                Text("\(r.port)").font(.system(size:13,weight:.semibold,design:.monospaced)).foregroundColor(t.accent).frame(width:80,alignment:.leading)
                                Text("TCP").font(.system(size:12,design:.monospaced)).foregroundColor(t.textSub).frame(width:70,alignment:.leading)
                                Text(r.svc).font(.system(size:13,weight:.medium)).foregroundColor(t.text).frame(width:140,alignment:.leading)
                                Text(r.desc).font(.system(size:12)).foregroundColor(t.textSub).frame(maxWidth:.infinity,alignment:.leading).lineLimit(1)
                            }
                            .padding(.horizontal,16).padding(.vertical,10)
                            .background(i%2==0 ? Color.clear : t.cardBgHover.opacity(0.3))
                            .overlay(alignment:.bottom){ if i<vm.results.count-1 { Rectangle().fill(t.border).frame(height:1).padding(.leading,16) } }
                        }
                    }
                }
                .frame(maxWidth:.infinity).frame(maxHeight:420)
                .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.cardBg))
                .clipShape(RoundedRectangle(cornerRadius:ThemeManager.radiusXs))
                .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1))
            } else {
                EmptyV(icon:"📋", text:loc.ready).padding(.vertical,40)
            }
        }
    }
    
    private func saveFile(content: String, defaultName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [.plainText]
        panel.begin { response in
            if response == .OK, let url = panel.url {
                try? content.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
    
    private func exportCSV() {
        saveFile(content: vm.csvString(), defaultName: "portscan.csv")
    }
    
    private func exportTXT() {
        saveFile(content: vm.txtString(), defaultName: "portscan.txt")
    }
}

// MARK: - Ping (1:1 web)

struct PingTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @ObservedObject var vm: PingViewModel
    var body: some View {
        let loc = lang.loc
        return Card(icon:"📡", title:loc.pingTest) {
            HStack(alignment:.bottom, spacing:12) {
                Field(label:loc.pingTarget) {
                    TxtField(text:$vm.hosts, placeholder:loc.pingHint, w:360, onSubmit: { vm.doPing() }).disabled(vm.ld)
                }
                Field(label:loc.pingCount) { NumF($vm.cnt,w:80,r:1...100,disabled:vm.ld) }
                VStack { Spacer(); Btn(title:loc.pingStart, style:.primary, action:vm.doPing, disabled:vm.ld) }
            }
            if let e=vm.err { Text("⚠ \(e)").font(.system(size:13)).foregroundColor(t.danger).padding(.top,12) }
            VStack(spacing:8) {
                if !vm.ld && vm.results.isEmpty && vm.liveHops.isEmpty {
                    EmptyV(icon:"📡", text:loc.pingHint).padding(.top,12)
                }
                // 实时跳数
                ForEach(vm.liveHops) { h in
                    Group {
                    if let r = h.rtt {
                        Text("\(h.bytes) bytes from \(h.fromIP): icmp_seq=\(h.seq) ttl=\(h.ttl) time=\(String(format:"%.3f", r)) ms")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(t.success)
                    } else {
                        Text("Request timeout for icmp_seq=\(h.seq)")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(t.warning)
                    }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(t.entryBg))
                }
                // 汇总
                ForEach(vm.results,id:\.host) { r in
                    VStack(alignment:.leading,spacing:6) {
                        HStack(spacing:4) {
                            Text("源地址:").font(.system(size:12)).foregroundColor(t.textSub)
                            Text(r.sourceIP).font(.system(size:13,weight:.medium,design:.monospaced)).foregroundColor(t.text)
                        }
                        HStack(spacing:4) {
                            Text("目的地址:").font(.system(size:12)).foregroundColor(t.textSub)
                            Text(r.host).font(.system(size:13,weight:.medium,design:.monospaced)).foregroundColor(t.text)
                            if r.resolvedIP != r.host {
                                Text("(\(r.resolvedIP))").font(.system(size:12,design:.monospaced)).foregroundColor(t.textSub)
                            }
                        }
                        Divider().padding(.vertical,4)
                        HStack(spacing:16) {
                            Text("📤 发送: \(r.sent)").font(.system(size:12))
                            Text("📥 接收: \(r.received)").font(.system(size:12)).foregroundColor(t.success)
                            Text("❌ 丢失: \(r.lost)").font(.system(size:12)).foregroundColor(t.danger)
                            if let a=r.avgRTT { Text("⏱ 平均: \(String(format:"%.1f",a)) ms").font(.system(size:12)) }
                        }.foregroundColor(t.textSub)
                    }
                    .padding(12).frame(maxWidth:.infinity,alignment:.leading)
                    .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
                }
            }
            .padding(.top,12)
        }
    }
}

// MARK: - TCPing (1:1 web)

struct TCPingTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @ObservedObject var vm: TCPingViewModel
    var body: some View {
        let loc = lang.loc
        return Card(icon:"🔌", title:loc.tcpingTest) {
            HStack(alignment:.bottom, spacing:12) {
                Field(label:loc.tcpingTarget) { TxtField(text:$vm.host, placeholder:"8.8.8.8", onSubmit: { vm.doPing() }).disabled(vm.ld) }
                Field(label:loc.tcpingPort) { NumF($vm.port,w:100,disabled:vm.ld) }
                Field(label:loc.tcpingCount) { NumF($vm.cnt,w:80,r:1...100,disabled:vm.ld) }
                VStack { Spacer(); Btn(title:loc.tcpingStart, style:.primary, action:vm.doPing, disabled:vm.ld) }
            }
            if let e=vm.err { Text("⚠ \(e)").font(.system(size:13)).foregroundColor(t.danger).padding(.top,12) }
            VStack(spacing: 4) {
                // 实时跳数
                ForEach(vm.liveHops) { h in
                    Group {
                    if let r = h.rtt {
                        Text("Connected to \(h.target) seq=\(h.seq) time=\(String(format:"%.3f", r)) ms")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(t.success)
                    } else {
                        Text("Connection to \(h.target) seq=\(h.seq) timeout")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(t.warning)
                    }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(t.entryBg))
                }
                // 汇总
                if let r = vm.res {
                VStack(alignment:.leading, spacing:6) {
                    HStack(spacing:4) {
                        Text("源地址:").font(.system(size:12)).foregroundColor(t.textSub)
                        Text(r.sourceIP).font(.system(size:13,weight:.medium,design:.monospaced)).foregroundColor(t.text)
                    }
                    HStack(spacing:4) {
                        Text("目的地址:").font(.system(size:12)).foregroundColor(t.textSub)
                        Text("\(r.host):\(r.port)").font(.system(size:13,weight:.medium,design:.monospaced)).foregroundColor(t.text)
                        if r.resolvedIP != r.host {
                            Text("(\(r.resolvedIP))").font(.system(size:12,design:.monospaced)).foregroundColor(t.textSub)
                        }
                    }
                    Divider().padding(.vertical,4)
                    HStack(spacing:16) {
                        Text("📤 发送: \(r.sent)").font(.system(size:12))
                        Text("📥 接收: \(r.received)").font(.system(size:12)).foregroundColor(t.success)
                        Text("❌ 丢失: \(r.lost)").font(.system(size:12)).foregroundColor(t.danger)
                        if let a=r.avgRTT { Text("⏱ 平均: \(String(format:"%.1f",a)) ms").font(.system(size:12)) }
                    }.foregroundColor(t.textSub)
                }
                .padding(12).frame(maxWidth:.infinity,alignment:.leading)
                .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
                .padding(.top,12)
                } else if !vm.ld && vm.liveHops.isEmpty {
                    EmptyV(icon:"🔌", text:loc.tcpingTarget).padding(.top,12)
                }
            }
            .padding(.top, 12)
        }
    }
}

// MARK: - Traceroute (1:1 web)

struct TracerouteTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @ObservedObject var vm: TracerouteViewModel
    var body: some View {
        let loc = lang.loc
        return Card(icon:"🗺️", title:loc.traceTitle) {
            HStack(alignment:.bottom, spacing:12) {
                Field(label:loc.traceTarget) { TxtField(text:$vm.host, placeholder:"8.8.8.8", onSubmit: { vm.doTrace() }).disabled(vm.run) }
                Field(label:loc.traceMaxHops) { NumF($vm.mh,w:80,r:1...64,disabled:vm.run) }
                Btn(title:loc.traceStart, style:.primary, action:vm.doTrace, disabled:vm.run)
                Btn(title:loc.traceStop, style:.danger, action:vm.stopTrace, disabled:!vm.run)
            }
            if vm.run { Text("\(loc.traceProgress) \(vm.host)...").font(.system(size:13)).foregroundColor(t.accent).padding(.top,8) }
            if let e=vm.err { Text("⚠ \(e)").font(.system(size:13)).foregroundColor(t.danger).padding(.top,8) }
            ScrollView {
                if vm.hops.isEmpty {
                    EmptyV(icon:"🗺️", text:loc.traceHint).frame(maxWidth:.infinity, maxHeight:420)
                } else {
                    LazyVStack(spacing:0) {
                        HStack(spacing:0) {
                            Text(loc.traceHop).frame(width:44,alignment:.leading)
                            Text(loc.traceIP).frame(maxWidth:.infinity,alignment:.leading)
                            Text(loc.traceLatency).frame(width:110,alignment:.leading)
                            Text(loc.traceStatus).frame(width:60,alignment:.leading)
                        }
                        .font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
                        .padding(.horizontal,16).padding(.vertical,12).background(t.entryBg)
                        .overlay(alignment:.bottom){ Rectangle().fill(t.border).frame(height:2) }
                        
                        ForEach(Array(vm.hops.enumerated()), id:\.element.id) { i, h in
                            HStack(spacing:0) {
                                Text("\(h.hop)").font(.system(size:13,weight:.semibold,design:.monospaced)).foregroundColor(t.accent).frame(width:44,alignment:.leading)
                                Text(h.ip).font(.system(size:13,design:.monospaced)).foregroundColor(t.text).frame(maxWidth:.infinity,alignment:.leading)
                                Text(h.avgRTT.map{String(format:"%.1f ms",$0)} ?? "*").font(.system(size:13,design:.monospaced)).foregroundColor(t.textSub).frame(width:110,alignment:.leading)
                                Text(h.status=="timeout" ? "⏱" : "✓").foregroundColor(h.status=="timeout" ? t.warning : t.success).frame(width:60,alignment:.leading)
                            }
                            .padding(.horizontal,16).padding(.vertical,10)
                            .overlay(alignment:.bottom){ if i<vm.hops.count-1 { Rectangle().fill(t.border).frame(height:1).padding(.horizontal,16) } }
                        }
                    }
                }
            }
            .frame(maxWidth:.infinity).frame(maxHeight:420)
            .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.cardBg))
            .clipShape(RoundedRectangle(cornerRadius:ThemeManager.radiusXs))
            .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1)).padding(.top,12)
        }
    }
}

// MARK: - IP Scan (1:1 web)

struct IPScanTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @ObservedObject var vm: IPScanViewModel
    var body: some View {
        let loc = lang.loc
        return Card(icon:"🌐", title:loc.ipscanTitle) {
            HStack(alignment:.bottom, spacing:12) {
                Field(label:loc.ipscanSubnet) { TxtField(text:$vm.subnet, placeholder:"172.17.175.1/24", w:200, onSubmit: { vm.doScan() }).disabled(vm.ld) }
                Btn(title:loc.ipscanStart, style:.primary, action:vm.doScan, disabled:vm.ld)
                Btn(title:loc.traceStop, style:.danger, action:vm.stopScan, disabled:!vm.ld)
            }
            if vm.ld || vm.total > 0 {
                ProgressV(scanned:vm.scanned, total:vm.total, running:vm.ld,
                          info: vm.subnet,
                          status: vm.ld ? "\(loc.scanning) \(vm.scanned)/\(vm.total)" : loc.scanDone)
            }
            VStack(spacing:0) {
                if !vm.items.isEmpty {
                    HStack {
                        Text("\(loc.ipscanAlive) \(vm.items.filter{$0.alive}.count)/\(vm.items.count)").font(.system(size:14,weight:.semibold)).foregroundColor(t.text)
                        CountBadge(count:vm.items.filter{$0.alive}.count)
                        Spacer()
                        Btn(title:loc.exportCSV, style:.ghost, action:{ exportCSV() }, sm:true, disabled:vm.items.isEmpty)
                        Btn(title:loc.exportTXT, style:.ghost, action:{ exportTXT() }, sm:true, disabled:vm.items.isEmpty)
                        Btn(title:loc.clear, style:.ghost, action:{ vm.clearResults() }, sm:true, disabled:vm.items.isEmpty)
                    }.padding(.top,12).padding(.bottom,12)
                }
                ScrollView {
                    if vm.items.isEmpty {
                        EmptyV(icon:"🌐", text:loc.traceHint).frame(maxWidth:.infinity, maxHeight:400)
                    } else {
                        LazyVStack(spacing:0) {
                            HStack(spacing:0) {
                                Text(loc.traceIP).frame(maxWidth:.infinity,alignment:.leading)
                                Text(loc.localStatus).frame(width:90,alignment:.leading)
                                Text(loc.traceLatency).frame(width:110,alignment:.leading)
                            }
                            .font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
                            .padding(.horizontal,16).padding(.vertical,12).background(t.entryBg)
                            .overlay(alignment:.bottom){ Rectangle().fill(t.border).frame(height:2) }
                            ForEach(Array(vm.items.enumerated()), id:\.element.id) { i, it in
                                HStack(spacing:0) {
                                    Text(it.ip).font(.system(size:13,design:.monospaced)).foregroundColor(t.text).frame(maxWidth:.infinity,alignment:.leading)
                                    Text(it.alive ? loc.ipscanAliveLabel : loc.ipscanOffline).foregroundColor(it.alive ? t.success : t.danger).frame(width:90,alignment:.leading)
                                    Text(it.rtt.map{String(format:"%.1f ms",$0)} ?? "-").font(.system(size:13,design:.monospaced)).foregroundColor(t.textSub).frame(width:110,alignment:.leading)
                                }
                                .padding(.horizontal,16).padding(.vertical,10)
                                .overlay(alignment:.bottom){ if i<vm.items.count-1 { Rectangle().fill(t.border).frame(height:1).padding(.horizontal,16) } }
                            }
                        }
                    }
                }
                .frame(maxWidth:.infinity).frame(maxHeight:420)
            }
            .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.cardBg))
            .clipShape(RoundedRectangle(cornerRadius:ThemeManager.radiusXs))
            .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1))
            .padding(.top,12)
        }
    }
    
    private func saveFile(content: String, defaultName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [.plainText]
        panel.begin { response in
            if response == .OK, let url = panel.url {
                try? content.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
    
    private func exportCSV() {
        saveFile(content: vm.csvString(), defaultName: "ipscan.csv")
    }
    
    private func exportTXT() {
        saveFile(content: vm.txtString(), defaultName: "ipscan.txt")
    }
}

// MARK: - Local Info (1:1 web)

// MARK: - Local Info (1:1 web)

struct LocalInfoTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    @State private var info:NetTools.LocalInfo?
    @State private var loading = true
    @State private var error: String?
    
    var body: some View {
        let loc = lang.loc
        return VStack(alignment:.leading, spacing:0) {
            // Card header
            HStack(spacing:8) {
                Text("💻").font(.system(size:16)).foregroundColor(t.accent)
                Text(loc.localTitle).font(.system(size:14,weight:.semibold)).foregroundColor(t.text)
                Spacer()
                Btn(title:loc.localRefresh, style:.ghost, action:fetchInfo, sm:true, disabled:loading)
            }.padding(.bottom,20)
            
            // Error
            if let e = error {
                Text("⚠ \(e)").font(.system(size:13)).foregroundColor(t.danger).padding(.bottom,12)
            }
            
            if let i = info {
                HStack(spacing:16) {
                    statItem(loc.localHostname, i.hostname)
                    statItem(loc.localOS, i.osVersion)
                    if !i.gateway.isEmpty { statItem(loc.localGateway, i.gateway) }
                    if !i.publicIP.isEmpty { statItem(loc.localPublicIP, i.publicIP) }
                }
                .font(.system(size:13,design:.monospaced))
                .padding(.horizontal,16).padding(.vertical,12)
                .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
                .padding(.bottom,16)
                
                if !i.dns.isEmpty {
                    HStack(spacing:6) {
                        Text(loc.localDNS).foregroundColor(t.textSub); Text(" ")
                        Text(i.dns.joined(separator:", ")).fontWeight(.bold).foregroundColor(t.text)
                    }
                    .font(.system(size:13,design:.monospaced))
                    .padding(.horizontal,16).padding(.vertical,12)
                    .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
                    .padding(.bottom,16)
                }
                
                if !i.interfaces.isEmpty {
                    ScrollView {
                        LazyVStack(spacing:0) {
                            HStack(spacing:0) {
                                Text(loc.localInterface).frame(width:80,alignment:.leading)
                                Text(loc.localIPv4).frame(width:140,alignment:.leading)
                                Text(loc.localNetmask).frame(width:120,alignment:.leading)
                                Text(loc.localMAC).frame(width:150,alignment:.leading)
                                Text(loc.localStatus).frame(maxWidth:.infinity,alignment:.leading)
                            }
                            .font(.system(size:11,weight:.semibold)).foregroundColor(t.textSub).textCase(.uppercase)
                            .padding(.horizontal,16).padding(.vertical,12).background(t.entryBg)
                            .overlay(alignment:.bottom){ Rectangle().fill(t.border).frame(height:2) }
                            
                            ForEach(Array(i.interfaces.enumerated()), id:\.element.id) { idx, f in
                                HStack(spacing:0) {
                                    Text(f.name)
                                        .font(.system(size:13,weight:.medium,design:.monospaced)).foregroundColor(t.text)
                                        .frame(width:80,alignment:.leading)
                                    Text(f.ipv4.isEmpty ? "-" : f.ipv4)
                                        .font(.system(size:13,weight:.semibold,design:.monospaced))
                                        .foregroundColor(f.ipv4.isEmpty ? t.textMuted : t.accent)
                                        .frame(width:140,alignment:.leading)
                                    Text(f.netmask.isEmpty ? "-" : f.netmask)
                                        .font(.system(size:12,design:.monospaced)).foregroundColor(f.netmask.isEmpty ? t.textMuted : t.textSub)
                                        .frame(width:120,alignment:.leading)
                                    Text(f.mac.isEmpty ? "-" : f.mac.lowercased())
                                        .font(.system(size:12,design:.monospaced)).foregroundColor(f.mac.isEmpty ? t.textMuted : t.textSub)
                                        .frame(width:150,alignment:.leading)
                                    Text(f.status=="up" ? loc.localConnected : loc.localDisconnected)
                                        .foregroundColor(f.status=="up" ? t.success : t.warning).fontWeight(.semibold)
                                        .frame(maxWidth:.infinity,alignment:.leading)
                                }
                                .font(.system(size:13))
                                .padding(.horizontal,16).padding(.vertical,10)
                                .background(idx%2==1 ? t.cardBgHover.opacity(0.3) : Color.clear)
                                .overlay(alignment:.bottom){
                                    if idx<i.interfaces.count-1 { Rectangle().fill(t.border).frame(height:1).padding(.leading,16) }
                                }
                            }
                        }
                    }
                    .frame(maxWidth:.infinity).frame(maxHeight:420)
                    .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.cardBg))
                    .clipShape(RoundedRectangle(cornerRadius:ThemeManager.radiusXs))
                    .overlay(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).stroke(t.border,lineWidth:1))
                } else {
                    HStack {
                        Spacer()
                        Text(loc.localNoInterface).font(.system(size:14,weight:.medium)).foregroundColor(t.textMuted)
                        Spacer()
                    }.padding(24)
                }
            } else if loading {
                HStack{Spacer()
                    Text(loc.localFetching).font(.system(size:14)).foregroundColor(t.textMuted)
                Spacer()}.padding(32)
            }
        }
        .padding(24)
        .background(RoundedRectangle(cornerRadius:ThemeManager.radius).fill(t.cardBg).shadow(color:t.shadow, radius:8, y:2))
        .overlay(RoundedRectangle(cornerRadius:ThemeManager.radius).stroke(t.border,lineWidth:1))
        .padding(.bottom,16)
        .onAppear { fetchInfo() }
    }
    
    // 1:1 web .stat
    private func statItem(_ label:String, _ value:String) -> some View {
        HStack(spacing:6) {
            Text(label).foregroundColor(t.textSub)
            Text(value).fontWeight(.bold).foregroundColor(t.text) // .stat-val
        }
    }
    
    private func fetchInfo() {
        loading = true; error = nil; info = nil
        DispatchQueue.global(qos:.userInitiated).async {
            let i = NetTools.getLocalInfo()
            DispatchQueue.main.async { info = i; loading = false }
        }
    }
}

// MARK: - Settings (1:1 web)

struct SettingsTab: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    var body: some View {
        let loc = lang.loc
        return Card(icon:"⚙️", title:loc.settingsTitle) {
            VStack(alignment:.leading, spacing:20) {
                VStack(alignment:.leading, spacing:12) {
                    Text(loc.settingsTheme).font(.system(size:12,weight:.bold)).foregroundColor(theme.textSub).textCase(.uppercase)
                    CustomSegmented(options: [
                        (loc.themeSystem, AppTheme.system),
                        (loc.themeLight, AppTheme.light),
                        (loc.themeDark, AppTheme.dark)
                    ], selection: $theme.theme).frame(width: 280)
                }
                VStack(alignment:.leading, spacing:12) {
                    Text(loc.settingsLanguage).font(.system(size:12,weight:.bold)).foregroundColor(theme.textSub).textCase(.uppercase)
                    CustomSegmented(options: Language.allCases.map { ($0.label, $0) }, selection: $lang.language).frame(width: 180)
                }
            }
        }
    }
}

// MARK: - About (1:1 web)

struct AboutTab: View {
    @EnvironmentObject var t: ThemeManager
    @EnvironmentObject var lang: LanguageManager
    var body: some View {
        let loc = lang.loc
        return Card(icon:"ℹ️", title:loc.aboutTitle) {
            VStack(alignment:.leading, spacing:0) {
                VStack(alignment:.leading, spacing:8) {
                    HStack(spacing:6) {
                        Text(loc.aboutAuthor).foregroundColor(t.textSub)
                        Text("叶驰").fontWeight(.bold).foregroundColor(t.text)
                    }
                    HStack(spacing:6) {
                        Text(loc.aboutEmail).foregroundColor(t.textSub)
                        Text("15651130607@163.com").fontWeight(.bold).foregroundColor(t.text)
                    }
                    HStack(spacing:6) {
                        Text(loc.aboutVersion).foregroundColor(t.textSub)
                        Text("1.0.0").fontWeight(.bold).foregroundColor(t.text)
                    }
                    HStack(spacing:6) {
                        Text(loc.aboutTech).foregroundColor(t.textSub)
                        Text(loc.aboutTechStack).fontWeight(.bold).foregroundColor(t.text)
                    }
                }
                .font(.system(size:13,design:.monospaced))
                .padding(12).frame(maxWidth:.infinity,alignment:.leading)
                .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
                .padding(.bottom,16)
                
                VStack(alignment:.leading, spacing:8) {
                    Text(loc.aboutDisclaimer)
                        .font(.system(size:13,weight:.bold))
                        .foregroundColor(t.text)
                        .padding(.bottom,4)
                    Text(loc.aboutDisclaimer1)
                        .font(.system(size:13)).foregroundColor(t.textSub)
                    Text(loc.aboutDisclaimer2)
                        .font(.system(size:13)).foregroundColor(t.textSub)
                    Text(loc.aboutDisclaimer3)
                        .font(.system(size:13)).foregroundColor(t.textSub)
                }
                .padding(16)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(RoundedRectangle(cornerRadius:ThemeManager.radiusXs).fill(t.entryBg))
            }
        }
    }
}
