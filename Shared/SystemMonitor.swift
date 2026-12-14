import Foundation
import Darwin
import IOKit.ps

// MARK: - Modelo

struct BatteryInfo {
    var level: Double          // 0...1
    var isCharging: Bool
    var onAC: Bool
    var minutesRemaining: Int? // nil si se está calculando
}

struct MemoryInfo {
    var total: UInt64
    var app: UInt64
    var wired: UInt64
    var compressed: UInt64
    var cached: UInt64
    var swapUsed: UInt64

    var used: UInt64 { app + wired + compressed }
    var usage: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

struct DiskInfo {
    var total: Int64
    var available: Int64
    var used: Int64 { max(total - available, 0) }
    var usage: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

struct SystemSnapshot {
    var date: Date
    var cpuUsage: Double        // 0...1
    var cpuUser: Double
    var cpuSystem: Double
    var coreUsages: [Double]
    var memory: MemoryInfo
    var disk: DiskInfo
    var netDown: Double         // bytes/s
    var netUp: Double           // bytes/s
    var battery: BatteryInfo?
    var uptime: TimeInterval
    var loadAverage: [Double]
    var thermal: ProcessInfo.ThermalState
    var cpuName: String
}

// MARK: - Muestreo

/// Guarda la muestra anterior para calcular uso de CPU y velocidad de red por diferencia.
final class SystemSampler {
    private var previousCores: [[UInt32]] = []
    private var previousNet: (down: UInt64, up: UInt64)?
    private var previousTime: Date?

    init() {}

    func sample() -> SystemSnapshot {
        let now = Date()
        let cores = SystemMonitor.coreTicks()
        let net = SystemMonitor.networkBytes()

        // CPU
        var coreUsages: [Double] = []
        var totalBusy: UInt64 = 0, totalUser: UInt64 = 0, totalSystem: UInt64 = 0, totalAll: UInt64 = 0
        if previousCores.count == cores.count {
            for (new, old) in zip(cores, previousCores) {
                let user = UInt64(new[Int(CPU_STATE_USER)] &- old[Int(CPU_STATE_USER)])
                let system = UInt64(new[Int(CPU_STATE_SYSTEM)] &- old[Int(CPU_STATE_SYSTEM)])
                let nice = UInt64(new[Int(CPU_STATE_NICE)] &- old[Int(CPU_STATE_NICE)])
                let idle = UInt64(new[Int(CPU_STATE_IDLE)] &- old[Int(CPU_STATE_IDLE)])
                let busy = user + system + nice
                let all = busy + idle
                coreUsages.append(all > 0 ? Double(busy) / Double(all) : 0)
                totalBusy += busy; totalUser += user + nice; totalSystem += system; totalAll += all
            }
        } else {
            coreUsages = Array(repeating: 0, count: cores.count)
        }

        // Red
        var down = 0.0, up = 0.0
        if let prev = previousNet, let prevTime = previousTime {
            let dt = now.timeIntervalSince(prevTime)
            if dt > 0 {
                down = net.down >= prev.down ? Double(net.down - prev.down) / dt : 0
                up = net.up >= prev.up ? Double(net.up - prev.up) / dt : 0
            }
        }

        previousCores = cores
        previousNet = net
        previousTime = now

        let total = Double(max(totalAll, 1))
        return SystemSnapshot(
            date: now,
            cpuUsage: totalAll > 0 ? Double(totalBusy) / total : 0,
            cpuUser: totalAll > 0 ? Double(totalUser) / total : 0,
            cpuSystem: totalAll > 0 ? Double(totalSystem) / total : 0,
            coreUsages: coreUsages,
            memory: SystemMonitor.memory(),
            disk: SystemMonitor.disk(),
            netDown: down,
            netUp: up,
            battery: SystemMonitor.battery(),
            uptime: ProcessInfo.processInfo.systemUptime,
            loadAverage: SystemMonitor.loadAverage(),
            thermal: ProcessInfo.processInfo.thermalState,
            cpuName: SystemMonitor.cpuName
        )
    }
}

enum SystemMonitor {
    /// Toma dos muestras separadas por `interval` segundos (para el widget).
    static func snapshot(interval: TimeInterval = 1.0) async -> SystemSnapshot {
        let sampler = SystemSampler()
        _ = sampler.sample()
        try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        return sampler.sample()
    }

    // MARK: CPU

    static func coreTicks() -> [[UInt32]] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let states = Int(CPU_STATE_MAX)
        return (0..<Int(cpuCount)).map { cpu in
            (0..<states).map { UInt32(bitPattern: info[states * cpu + $0]) }
        }
    }

    static let cpuName: String = {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Mac" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }()

    static func loadAverage() -> [Double] {
        var loads = [Double](repeating: 0, count: 3)
        return getloadavg(&loads, 3) == 3 ? loads : []
    }

    // MARK: Memoria

    static func memory() -> MemoryInfo {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return MemoryInfo(total: total, app: 0, wired: 0, compressed: 0, cached: 0, swapUsed: 0)
        }
        let page = UInt64(getpagesize())
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let app = (internalPages > purgeable ? internalPages - purgeable : 0) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let cached = (UInt64(stats.external_page_count) + purgeable) * page

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)

        return MemoryInfo(total: total, app: app, wired: wired, compressed: compressed,
                          cached: cached, swapUsed: swap.xsu_used)
    }

    // MARK: Disco

    static func disk() -> DiskInfo {
        let url = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                         .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return DiskInfo(total: 0, available: 0) }
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let available = values.volumeAvailableCapacityForImportantUsage
            ?? Int64(values.volumeAvailableCapacity ?? 0)
        return DiskInfo(total: total, available: available)
    }

    // MARK: Red

    static func networkBytes() -> (down: UInt64, up: UInt64) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }
        var down: UInt64 = 0, up: UInt64 = 0
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let iface = ptr.pointee
            guard let addr = iface.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  (iface.ifa_flags & UInt32(IFF_UP)) != 0,
                  let data = iface.ifa_data else { continue }
            let name = String(cString: iface.ifa_name)
            // Interfaces físicas (Wi‑Fi / Ethernet); se excluyen loopback, VPN y puentes para no contar doble
            guard name.hasPrefix("en") else { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            down += UInt64(stats.ifi_ibytes)
            up += UInt64(stats.ifi_obytes)
        }
        return (down, up)
    }

    // MARK: Batería

    static func battery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = desc[kIOPSIsChargingKey] as? Bool ?? false
            let onAC = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let key = charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            let minutes = (desc[key] as? Int).flatMap { $0 > 0 ? $0 : nil }
            return BatteryInfo(level: max > 0 ? Double(current) / Double(max) : 0,
                               isCharging: charging, onAC: onAC, minutesRemaining: minutes)
        }
        return nil
    }
}

// MARK: - Formato

enum Fmt {
    static func percent(_ v: Double) -> String {
        "\(Int((v * 100).rounded())) %"
    }

    static func bytes(_ v: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .memory)
    }

    static func diskBytes(_ v: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: v, countStyle: .file)
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB]
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
    }

    static func uptime(_ t: TimeInterval) -> String {
        let total = Int(t)
        let d = total / 86_400, h = (total % 86_400) / 3600, m = (total % 3600) / 60
        if d > 0 { return "\(d) d \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }

    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }

    static func thermal(_ s: ProcessInfo.ThermalState) -> String {
        switch s {
        case .nominal: "Normal"
        case .fair: "Templado"
        case .serious: "Alto"
        case .critical: "Crítico"
        @unknown default: "—"
        }
    }

    static var shortChipName: String {
        SystemMonitor.cpuName.replacingOccurrences(of: "Apple ", with: "")
    }
}
