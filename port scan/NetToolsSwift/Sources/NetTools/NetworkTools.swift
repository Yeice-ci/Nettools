import Foundation

// MARK: - Network Tools

class NetTools {
    
    // MARK: Port Scanner
    
    struct ScanResult: Identifiable {
        let id = UUID()
        let ip: String
        let port: Int
        let service: String
        let description: String
    }
    
    // 取消标志
    private static var _cancelScan = false
    private static let _cancelLock = NSLock()
    
    static func cancelScan() {
        _cancelLock.lock()
        _cancelScan = true
        _cancelLock.unlock()
    }
    
    private static func isCancelled() -> Bool {
        _cancelLock.lock()
        defer { _cancelLock.unlock() }
        return _cancelScan
    }
    
    static func scanPorts(
        target: String,
        startPort: Int,
        endPort: Int,
        threads: Int = 300,
        timeout: TimeInterval = 0.2,
        onProgress: @escaping (Int, Int) -> Void,
        onResult: @escaping (ScanResult) -> Void,
        completion: @escaping () -> Void
    ) {
        // 重置取消标志
        _cancelLock.lock()
        _cancelScan = false
        _cancelLock.unlock()
        
        DispatchQueue.global(qos: .userInitiated).async {
            let queue = DispatchQueue(label: "scan.queue", attributes: .concurrent)
            let group = DispatchGroup()
            let semaphore = DispatchSemaphore(value: threads)
            var scanned = 0
            let total = endPort - startPort + 1
            let lock = NSLock()
            
            for port in startPort...endPort {
                if isCancelled() { break }
                semaphore.wait()
                if isCancelled() { semaphore.signal(); break }
                group.enter()
                queue.async {
                    defer { semaphore.signal(); group.leave() }
                    
                    guard !isCancelled() else { return }
                    
                    if checkPort(target, port, timeout: timeout) {
                        let svc = getService(port)
                        onResult(ScanResult(ip: target, port: port, service: svc.name, description: svc.desc))
                    }
                    
                    lock.lock()
                    scanned += 1
                    let current = scanned
                    lock.unlock()
                    
                    DispatchQueue.main.async { onProgress(current, total) }
                }
            }
            
            group.wait()
            DispatchQueue.main.async { completion() }
        }
    }
    
    private static func checkPort(_ host: String, _ port: Int, timeout: TimeInterval) -> Bool {
        let sock = socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { close(sock) }
        
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(port).bigEndian
        
        if let ip = resolveHost(host) {
            addr.sin_addr = ip
        } else {
            return false
        }
        
        // Set non-blocking
        let flags = fcntl(sock, F_GETFL, 0)
        _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)
        
        let addrPtr = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { $0 } }
        _ = connect(sock, addrPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
        
        // 用 poll() 替代有 bug 的 select() + fd_set
        var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
        let pollTimeout = Int32(timeout * 1000)
        let ret = poll(&pfd, 1, pollTimeout)
        
        if ret > 0 {
            var err: Int32 = 0
            var errLen = socklen_t(MemoryLayout<Int32>.size)
            getsockopt(sock, SOL_SOCKET, SO_ERROR, &err, &errLen)
            return err == 0
        }
        return false
    }
    
    private static func resolveHost(_ host: String) -> in_addr? {
        var hints = addrinfo(
            ai_flags: 0,
            ai_family: AF_INET,
            ai_socktype: SOCK_STREAM,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var res: UnsafeMutablePointer<addrinfo>?
        let ret = getaddrinfo(host, nil, &hints, &res)
        guard ret == 0, let result = res else { return nil }
        defer { freeaddrinfo(result) }
        return result.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
    }
    
    struct ServiceInfo { let name: String; let desc: String }
    
    static func getService(_ port: Int) -> ServiceInfo {
        let map: [Int: (String, String)] = [
            21: ("FTP", "File Transfer Protocol"),
            22: ("SSH", "Secure Shell"),
            23: ("Telnet", "Telnet Remote Login"),
            25: ("SMTP", "Simple Mail Transfer"),
            53: ("DNS", "Domain Name System"),
            80: ("HTTP", "Web Server"),
            110: ("POP3", "Post Office Protocol v3"),
            135: ("RPC", "Remote Procedure Call"),
            139: ("NetBIOS", "NetBIOS Session"),
            143: ("IMAP", "IMAP Mail"),
            443: ("HTTPS", "Secure Web Server"),
            445: ("SMB", "Samba / Windows Share"),
            993: ("IMAPS", "Secure IMAP"),
            995: ("POP3S", "Secure POP3"),
            1433: ("MSSQL", "Microsoft SQL Server"),
            1521: ("Oracle", "Oracle Database"),
            1723: ("PPTP", "VPN Tunneling"),
            3000: ("Dev-Server", "Development Server"),
            3306: ("MySQL", "MySQL Database"),
            3389: ("RDP", "Remote Desktop"),
            5000: ("Flask", "Flask Dev Server / UPnP"),
            5432: ("PostgreSQL", "PostgreSQL Database"),
            5900: ("VNC", "Virtual Network Computing"),
            6379: ("Redis", "Redis Database"),
            7000: ("afs3", "AFS3-FILESERVER"),
            8080: ("HTTP-Alt", "Alternative Web Server"),
            8090: ("HTTP-Alt", "Alternative Web Server"),
            8443: ("HTTPS-Alt", "Alternative HTTPS"),
            9090: ("WebSocket", "WebSocket Server"),
            27017: ("MongoDB", "MongoDB Database"),
        ]
        if let svc = map[port] { return ServiceInfo(name: svc.0, desc: svc.1) }
        return ServiceInfo(name: "unknown", desc: "Unknown Service")
    }
    
    // MARK: - Ping
    
    struct PingHop {
        let seq: Int
        let ttl: Int
        let rtt: Double?
        let status: String
    }
    
    struct PingResult {
        let host: String
        let sourceIP: String
        let resolvedIP: String
        let sent: Int
        let received: Int
        let lost: Int
        let minRTT: Double?
        let avgRTT: Double?
        let maxRTT: Double?
        let hops: [PingHop]
    }
    
    static func ping(_ host: String, count: Int = 4, timeout: TimeInterval = 2) -> PingResult {
        var hops: [PingHop] = []
        var rtts: [Double] = []
        var resolvedIP = host
        let sourceIP = getLocalIP()
        
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/ping")
        proc.arguments = ["-c", "\(count)", "-W", "\(Int(timeout * 1000))", host]
        
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return PingResult(host: host, sourceIP: sourceIP, resolvedIP: host, sent: count, received: 0,
                              lost: count, minRTT: nil, avgRTT: nil, maxRTT: nil, hops: hops)
        }
        
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        
        for line in output.components(separatedBy: "\n") {
            if line.contains("icmp_seq") {
                let seqMatch = try? NSRegularExpression(pattern: "icmp_seq=(\\d+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
                let ttlMatch = try? NSRegularExpression(pattern: "ttl=(\\d+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
                let timeMatch = try? NSRegularExpression(pattern: "time=([\\d.]+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
                
                let seq = seqMatch.flatMap { Int(line[Range($0.range(at: 1), in: line)!]) } ?? 0
                let ttl = ttlMatch.flatMap { Int(line[Range($0.range(at: 1), in: line)!]) } ?? 0
                let rtt = timeMatch.flatMap { Double(line[Range($0.range(at: 1), in: line)!]) }
                
                hops.append(PingHop(seq: seq, ttl: ttl, rtt: rtt, status: rtt != nil ? "ok" : "timeout"))
                if let r = rtt { rtts.append(r) }
            }
            if line.contains("from ") && resolvedIP == host {
                if let m = try? NSRegularExpression(pattern: "from\\s+([\\d.]+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                   let r = Range(m.range(at: 1), in: line) {
                    resolvedIP = String(line[r])
                }
            }
        }
        
        let sent = count
        let received = hops.count
        let lost = sent - received
        
        return PingResult(
            host: host, sourceIP: sourceIP, resolvedIP: resolvedIP, sent: sent, received: received, lost: lost,
            minRTT: rtts.min(), avgRTT: rtts.isEmpty ? nil : rtts.reduce(0,+) / Double(rtts.count),
            maxRTT: rtts.max(), hops: hops
        )
    }
    
    // MARK: - TCPing (实时回调版)
    
    static func tcpingLive(_ host: String, port: Int, count: Int = 4, timeout: TimeInterval = 2,
                           onResult: @escaping (PingHop) -> Void, completion: @escaping () -> Void) {
        let srcIP = getLocalIP()
        let resolved = resolveHostStr(host) ?? host
        // 先回调头部信息
        DispatchQueue.main.async {
            onResult(PingHop(seq: -1, ttl: 0, rtt: nil, status: "header:\(srcIP):\(host):\(port):\(resolved)"))
        }
        DispatchQueue.global(qos: .userInitiated).async {
            for i in 0..<count {
                let start = Date()
                let ok = checkPort(host, port, timeout: timeout)
                let rtt = Date().timeIntervalSince(start) * 1000
                let hop = PingHop(seq: i, ttl: ok ? 64 : 0, rtt: ok ? rtt : nil, status: ok ? "ok" : "timeout")
                DispatchQueue.main.async { onResult(hop) }
            }
            DispatchQueue.main.async { completion() }
        }
    }
    
    // MARK: - Ping (实时回调版)
    
    static func pingLive(_ host: String, count: Int = 4, timeout: TimeInterval = 2,
                         onResult: @escaping (PingHop) -> Void, completion: @escaping () -> Void) {
        let srcIP = getLocalIP()
        DispatchQueue.main.async {
            onResult(PingHop(seq: -1, ttl: 0, rtt: nil, status: "header:\(srcIP):\(host)"))
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/sbin/ping")
            proc.arguments = ["-c", "\(count)", "-W", "\(Int(timeout * 1000))", host]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            
            var buffer = ""
            let lock = NSLock()
            
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let str = String(data: data, encoding: .utf8) else { return }
                lock.lock()
                buffer += str
                while let nl = buffer.firstIndex(of: "\n") {
                    let line = String(buffer[..<nl])
                    buffer = String(buffer[buffer.index(after: nl)...])
                    lock.unlock()
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty, trimmed.contains("icmp_seq"),
                       !trimmed.contains("---"), !trimmed.contains("packets"), !trimmed.contains("round-trip") {
                        let seqMatch = (try? NSRegularExpression(pattern: "icmp_seq[=\\s](\\d+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                        let seq = seqMatch.flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                        let isTimeout = trimmed.contains("Request timeout") || trimmed.contains("Time to live exceeded")
                        if isTimeout {
                            DispatchQueue.main.async { onResult(PingHop(seq: seq, ttl: 0, rtt: nil, status: "timeout")) }
                        } else {
                            let bytes = (try? NSRegularExpression(pattern: "(\\d+)\\s*bytes").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                                .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                            let from = (try? NSRegularExpression(pattern: "from\\s+([\\d.]+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                                .flatMap { Range($0.range(at: 1), in: trimmed) }.map { String(trimmed[$0]) } ?? ""
                            let ttl = (try? NSRegularExpression(pattern: "ttl=(\\d+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                                .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                            let rtt = (try? NSRegularExpression(pattern: "time=([\\d.]+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                                .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Double(trimmed[$0]) }
                            let extra = rtt != nil ? "ok:\(from):\(ttl):\(bytes)" : "timeout"
                            DispatchQueue.main.async { onResult(PingHop(seq: seq, ttl: ttl, rtt: rtt, status: extra)) }
                        }
                    }
                    lock.lock()
                }
                lock.unlock()
            }
            
            proc.terminationHandler = { _ in
                pipe.fileHandleForReading.readabilityHandler = nil
                let tail = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                lock.lock()
                buffer += tail
                let remaining = buffer.components(separatedBy: "\n")
                buffer = ""
                lock.unlock()
                for line in remaining {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty, trimmed.contains("icmp_seq"),
                          !trimmed.contains("---"), !trimmed.contains("packets"), !trimmed.contains("round-trip") else { continue }
                    let seqMatch = (try? NSRegularExpression(pattern: "icmp_seq[=\\s](\\d+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                    let seq = seqMatch.flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                    let isTimeout = trimmed.contains("Request timeout") || trimmed.contains("Time to live exceeded")
                    if isTimeout {
                        DispatchQueue.main.async { onResult(PingHop(seq: seq, ttl: 0, rtt: nil, status: "timeout")) }
                    } else {
                        let bytes = (try? NSRegularExpression(pattern: "(\\d+)\\s*bytes").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                            .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                        let from = (try? NSRegularExpression(pattern: "from\\s+([\\d.]+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                            .flatMap { Range($0.range(at: 1), in: trimmed) }.map { String(trimmed[$0]) } ?? ""
                        let ttl = (try? NSRegularExpression(pattern: "ttl=(\\d+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                            .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Int(trimmed[$0]) } ?? 0
                        let rtt = (try? NSRegularExpression(pattern: "time=([\\d.]+)").firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)))
                            .flatMap { Range($0.range(at: 1), in: trimmed) }.flatMap { Double(trimmed[$0]) }
                        let extra = rtt != nil ? "ok:\(from):\(ttl):\(bytes)" : "timeout"
                        DispatchQueue.main.async { onResult(PingHop(seq: seq, ttl: ttl, rtt: rtt, status: extra)) }
                    }
                }
                DispatchQueue.main.async { completion() }
            }
            
            do { try proc.run() } catch { DispatchQueue.main.async { completion() } }
        }
    }
    
    struct TCPingResult {
        let host: String
        let port: Int
        let sourceIP: String
        let resolvedIP: String
        let sent: Int
        let received: Int
        let lost: Int
        let minRTT: Double?
        let avgRTT: Double?
        let maxRTT: Double?
        let hops: [PingHop]
    }
    
    private static func getLocalIP() -> String {
        let sock = socket(AF_INET, SOCK_DGRAM, 0)
        guard sock >= 0 else { return "0.0.0.0" }
        defer { close(sock) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("8.8.8.8")
        addr.sin_port = UInt16(53).bigEndian
        _ = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        var local = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard getsockname(sock, withUnsafeMutablePointer(to: &local) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { $0 } }, &len) == 0 else { return "0.0.0.0" }
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &local.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN))
        return String(cString: buf)
    }
    
    static func tcping(_ host: String, port: Int, count: Int = 4, timeout: TimeInterval = 2) -> TCPingResult {
        var hops: [PingHop] = []
        var rtts: [Double] = []
        var resolvedIP = host
        
        if let ip = resolveHostStr(host) { resolvedIP = ip }
        
        for i in 0..<count {
            let start = Date()
            let ok = checkPort(host, port, timeout: timeout)
            let rtt = Date().timeIntervalSince(start) * 1000
            
            if ok {
                hops.append(PingHop(seq: i, ttl: 64, rtt: rtt, status: "ok"))
                rtts.append(rtt)
            } else {
                hops.append(PingHop(seq: i, ttl: 0, rtt: nil, status: "timeout"))
            }
        }
        
        return TCPingResult(
            host: host, port: port, sourceIP: getLocalIP(), resolvedIP: resolvedIP,
            sent: count, received: hops.filter { $0.status == "ok" }.count,
            lost: hops.filter { $0.status != "ok" }.count,
            minRTT: rtts.min(), avgRTT: rtts.isEmpty ? nil : rtts.reduce(0,+) / Double(rtts.count),
            maxRTT: rtts.max(), hops: hops
        )
    }
    
    static func resolveHostStr(_ host: String) -> String? {
        var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_STREAM,
                             ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &res) == 0, let r = res else { return nil }
        defer { freeaddrinfo(r) }
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        _ = r.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { ptr in
            inet_ntop(AF_INET, &ptr.pointee.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN))
        }
        return String(cString: buf)
    }
    
    // MARK: - Traceroute
    
    struct TraceHop: Identifiable {
        let id = UUID()
        let hop: Int
        let ip: String
        let avgRTT: Double?
        let status: String // "ok", "timeout", "hop"
    }
    
    private static var currentTraceProcess: Process?
    private static var currentTracePipe: Pipe?
    private static let traceLock = NSLock()
    
    static func cancelTraceroute() {
        traceLock.lock()
        currentTracePipe?.fileHandleForReading.readabilityHandler = nil
        currentTraceProcess?.terminate()
        currentTraceProcess = nil
        currentTracePipe = nil
        traceLock.unlock()
    }
    
    static func traceroute(_ host: String, maxHops: Int = 30, timeout: TimeInterval = 3,
                           onHop: @escaping (TraceHop) -> Void, completion: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/traceroute")
            proc.arguments = ["-m", "\(maxHops)", "-w", "\(Int(timeout))", host]
            
            // 保存引用以便取消
            let pipe = Pipe()
            traceLock.lock()
            currentTraceProcess = proc
            currentTracePipe = pipe
            traceLock.unlock()
            defer {
                traceLock.lock()
                currentTraceProcess = nil
                currentTracePipe = nil
                traceLock.unlock()
            }
            
            proc.standardOutput = pipe
            proc.standardError = pipe
            
            var buffer = ""
            let lock = NSLock()
            
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let str = String(data: data, encoding: .utf8) else { return }
                lock.lock()
                buffer += str
                while let nl = buffer.firstIndex(of: "\n") {
                    let line = String(buffer[..<nl])
                    buffer = String(buffer[buffer.index(after: nl)...])
                    lock.unlock()
                    processTraceLine(line, onHop: onHop)
                    lock.lock()
                }
                lock.unlock()
            }
            
            proc.terminationHandler = { _ in
                pipe.fileHandleForReading.readabilityHandler = nil
                lock.lock()
                if !buffer.isEmpty {
                    let remaining = buffer
                    buffer = ""
                    lock.unlock()
                    processTraceLine(remaining, onHop: onHop)
                } else {
                    lock.unlock()
                }
                DispatchQueue.main.async { completion() }
            }
            
            do {
                try proc.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                DispatchQueue.main.async { completion() }
            }
        }
    }
    
    private static func processTraceLine(_ line: String, onHop: @escaping (TraceHop) -> Void) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              !trimmed.lowercased().hasPrefix("traceroute"),
              !trimmed.lowercased().hasPrefix("tracing") else { return }
        
        let pattern = "^\\s*(\\d+)\\s+(.*)"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let hopRange = Range(match.range(at: 1), in: trimmed),
              let restRange = Range(match.range(at: 2), in: trimmed),
              let hopNum = Int(trimmed[hopRange]) else { return }
        
        let rest = String(trimmed[restRange])
        // 优先提取括号内的 IP（反解了主机名的情况），再尝试直接匹配 IP
        let ipParen = try? NSRegularExpression(pattern: "\\((\\d+\\.\\d+\\.\\d+\\.\\d+)\\)").firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest))
        let ipDirect = (try? NSRegularExpression(pattern: "^(\\d+\\.\\d+\\.\\d+\\.\\d+)").firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)))
        let hopIP: String
        if let m = ipParen, let r = Range(m.range(at: 1), in: rest) {
            hopIP = String(rest[r])
        } else if let m = ipDirect, let r = Range(m.range(at: 1), in: rest) {
            hopIP = String(rest[r])
        } else {
            hopIP = "*"
        }
        
        let rttPattern = "(\\d+\\.?\\d*)\\s*ms"
        let rttRegex = try? NSRegularExpression(pattern: rttPattern)
        let rtts = rttRegex?.matches(in: rest, range: NSRange(rest.startIndex..., in: rest)).compactMap {
            Range($0.range(at: 1), in: rest).flatMap { Double(rest[$0]) }
        } ?? []
        
        let avg = rtts.isEmpty ? nil : rtts.reduce(0,+) / Double(rtts.count)
        let status = hopIP != "*" ? "hop" : "timeout"
        
        let hop = TraceHop(hop: hopNum, ip: hopIP, avgRTT: avg, status: status)
        DispatchQueue.main.async { onHop(hop) }
    }
    
    // MARK: - Local Info
    
    static func convertNetmask(_ mask: String) -> String {
        // Convert hex netmask like "0xff000000" to dotted decimal "255.0.0.0"
        let hex = mask.replacingOccurrences(of: "0x", with: "").replacingOccurrences(of: "0X", with: "")
        guard hex.count == 8, let val = UInt32(hex, radix: 16) else { return mask }
        return "\((val>>24)&0xFF).\((val>>16)&0xFF).\((val>>8)&0xFF).\(val&0xFF)"
    }
    
    struct LocalInfo {
        let hostname: String
        let osVersion: String
        let interfaces: [InterfaceInfo]
        let gateway: String
        let dns: [String]
        let publicIP: String
    }
    
    struct InterfaceInfo: Identifiable {
        let id = UUID()
        let name: String
        let ipv4: String
        let netmask: String
        let mac: String
        let status: String
    }
    
    static func getLocalInfo() -> LocalInfo {
        let hostname = ProcessInfo.processInfo.hostName
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        
        var interfaces: [InterfaceInfo] = []
        var gateway = ""
        var dns: [String] = []
        
        // Get interfaces
        let ifconfigProc = Process()
        ifconfigProc.executableURL = URL(fileURLWithPath: "/sbin/ifconfig")
        ifconfigProc.arguments = ["-a"]
        let ifPipe = Pipe()
        ifconfigProc.standardOutput = ifPipe
        try? ifconfigProc.run()
        ifconfigProc.waitUntilExit()
        
        let ifOut = String(data: ifPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        var currentName = ""
        var currentIP = ""
        var currentMask = ""
        var currentMac = ""
        
        for line in ifOut.components(separatedBy: "\n") {
            if let m = try? NSRegularExpression(pattern: "^(\\S+?):\\s").firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
                if !currentName.isEmpty && (!currentIP.isEmpty || !currentMac.isEmpty) {
                    interfaces.append(InterfaceInfo(name: currentName, ipv4: currentIP, netmask: convertNetmask(currentMask), mac: currentMac, status: "up"))
                }
                currentName = String(line[Range(m.range(at: 1), in: line)!])
                currentIP = ""; currentMask = ""; currentMac = ""
            }
            if let m = try? NSRegularExpression(pattern: "inet\\s+(\\d+\\.\\d+\\.\\d+\\.\\d+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
                currentIP = String(line[Range(m.range(at: 1), in: line)!])
            }
            if let m = try? NSRegularExpression(pattern: "netmask\\s+([0-9a-fx\\.]+)").firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
                currentMask = String(line[Range(m.range(at: 1), in: line)!])
            }
            if let m = try? NSRegularExpression(pattern: "ether\\s+([0-9a-f:]{17})").firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
                currentMac = String(line[Range(m.range(at: 1), in: line)!])
            }
        }
        
        // Gateway
        let gwProc = Process()
        gwProc.executableURL = URL(fileURLWithPath: "/sbin/route")
        gwProc.arguments = ["-n", "get", "default"]
        let gwPipe = Pipe()
        gwProc.standardOutput = gwPipe
        try? gwProc.run()
        gwProc.waitUntilExit()
        let gwOut = String(data: gwPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if let m = try? NSRegularExpression(pattern: "gateway:\\s+(\\d+\\.\\d+\\.\\d+\\.\\d+)").firstMatch(in: gwOut, range: NSRange(gwOut.startIndex..., in: gwOut)),
           let r = Range(m.range(at: 1), in: gwOut) {
            gateway = String(gwOut[r])
        }
        
        // DNS
        let dnsProc = Process()
        dnsProc.executableURL = URL(fileURLWithPath: "/usr/sbin/scutil")
        dnsProc.arguments = ["--dns"]
        let dnsPipe = Pipe()
        dnsProc.standardOutput = dnsPipe
        try? dnsProc.run()
        dnsProc.waitUntilExit()
        let dnsOut = String(data: dnsPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if let regex = try? NSRegularExpression(pattern: "nameserver\\[[^\\]]*\\]\\s*:\\s*(\\d+\\.\\d+\\.\\d+\\.\\d+)") {
            for m in regex.matches(in: dnsOut, range: NSRange(dnsOut.startIndex..., in: dnsOut)) {
                if let r = Range(m.range(at: 1), in: dnsOut) {
                    let ip = String(dnsOut[r])
                    if !dns.contains(ip) { dns.append(ip) }
                }
            }
        }
        
        return LocalInfo(hostname: hostname, osVersion: osVersion, interfaces: interfaces,
                         gateway: gateway, dns: dns, publicIP: "")
    }
}
