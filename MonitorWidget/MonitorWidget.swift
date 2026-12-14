import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Timeline

struct MonitorEntry: TimelineEntry {
    let date: Date
    let snapshot: SystemSnapshot
}

struct MonitorProvider: TimelineProvider {
    func placeholder(in context: Context) -> MonitorEntry {
        MonitorEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (MonitorEntry) -> Void) {
        if context.isPreview {
            completion(MonitorEntry(date: .now, snapshot: .preview))
            return
        }
        Task {
            let s = await SystemMonitor.snapshot(interval: 0.5)
            completion(MonitorEntry(date: s.date, snapshot: s))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MonitorEntry>) -> Void) {
        Task {
            let s = await SystemMonitor.snapshot(interval: 1.0)
            let entry = MonitorEntry(date: s.date, snapshot: s)
            // Pedimos refrescar en 5 min; macOS decide el momento exacto según su presupuesto
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(5 * 60))))
        }
    }
}

/// Botón interactivo: al pulsarlo, el sistema recarga el widget
struct RefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Actualizar monitor"
    static var description = IntentDescription("Vuelve a medir el uso de recursos.")
    func perform() async throws -> some IntentResult { .result() }
}

// MARK: - Widget

@main
struct MonitorWidgetBundle: WidgetBundle {
    var body: some Widget {
        MonitorWidget()
    }
}

struct MonitorWidget: Widget {
    let kind = "MonitorWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MonitorProvider()) { entry in
            MonitorWidgetView(entry: entry)
                .containerBackground(for: .widget) { Palette.background }
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Monitor de recursos")
        .description("CPU, memoria, disco, batería y red de tu Mac.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MonitorWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MonitorEntry

    var body: some View {
        switch family {
        case .systemSmall: SmallView(s: entry.snapshot)
        case .systemMedium: MediumView(s: entry.snapshot)
        default: LargeView(s: entry.snapshot)
        }
    }
}

// MARK: - Piezas comunes

private struct RefreshButton: View {
    var body: some View {
        Button(intent: RefreshIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }
}

private struct UpdatedLabel: View {
    let date: Date
    var body: some View {
        Text(date, style: .time)
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.tertiary)
    }
}

private struct GaugeTile: View {
    let title: String
    let value: Double
    let color: Color
    let icon: String
    var text: String? = nil
    var detail: String? = nil
    var size: CGFloat = 52

    var body: some View {
        VStack(spacing: 4) {
            RingGauge(value: value, color: color, lineWidth: size * 0.12, fontSize: size * 0.24, text: text)
                .frame(width: size, height: size)
            Label(title, systemImage: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(.system(size: 8.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private func fourthGauge(_ s: SystemSnapshot) -> (title: String, value: Double, color: Color, icon: String, text: String?, detail: String) {
    if let b = s.battery {
        let detail = b.isCharging ? "Cargando" : (b.onAC ? "Conectado" : (b.minutesRemaining.map { Fmt.minutes($0) } ?? "Batería"))
        return ("Batería", b.level, Palette.batteryColor(b),
                b.isCharging ? "battery.100.bolt" : "battery.75", nil, detail)
    }
    return ("Disco", s.disk.usage, Palette.load(s.disk.usage, base: Palette.disk), "internaldrive",
            nil, "\(Fmt.diskBytes(s.disk.available)) libres")
}

// MARK: - Pequeño

private struct SmallView: View {
    let s: SystemSnapshot

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(Fmt.shortChipName)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                Spacer()
                RefreshButton()
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    mini("CPU", s.cpuUsage, Palette.load(s.cpuUsage, base: Palette.cpu))
                    mini("RAM", s.memory.usage, Palette.load(s.memory.usage, base: Palette.memory))
                }
                GridRow {
                    mini("Disco", s.disk.usage, Palette.load(s.disk.usage, base: Palette.disk))
                    if let b = s.battery {
                        mini(b.isCharging ? "⚡︎ Bat." : "Batería", b.level, Palette.batteryColor(b))
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(Fmt.rate(s.netDown), systemImage: "arrow.down")
                                .foregroundStyle(Palette.down)
                            Label(Fmt.rate(s.netUp), systemImage: "arrow.up")
                                .foregroundStyle(Palette.up)
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    }
                }
            }
        }
    }

    private func mini(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(spacing: 3) {
            RingGauge(value: value, color: color, lineWidth: 5.5, fontSize: 11.5)
                .frame(width: 44, height: 44)
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Mediano

private struct MediumView: View {
    let s: SystemSnapshot

    var body: some View {
        let g = fourthGauge(s)
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "cpu").foregroundStyle(Palette.cpu)
                Text(Fmt.shortChipName).font(.system(size: 12, weight: .bold)).lineLimit(1)
                Spacer()
                UpdatedLabel(date: s.date)
                RefreshButton()
            }
            HStack(spacing: 4) {
                GaugeTile(title: "CPU", value: s.cpuUsage, color: Palette.load(s.cpuUsage, base: Palette.cpu),
                          icon: "cpu", detail: "\(s.coreUsages.count) núcleos")
                GaugeTile(title: "RAM", value: s.memory.usage, color: Palette.load(s.memory.usage, base: Palette.memory),
                          icon: "memorychip", detail: "\(Fmt.bytes(s.memory.used)) / \(Fmt.bytes(s.memory.total))")
                if s.battery != nil {
                    GaugeTile(title: "Disco", value: s.disk.usage, color: Palette.load(s.disk.usage, base: Palette.disk),
                              icon: "internaldrive", detail: "\(Fmt.diskBytes(s.disk.available)) libres")
                }
                GaugeTile(title: g.title, value: g.value, color: g.color, icon: g.icon, text: g.text, detail: g.detail)
            }
            HStack {
                Label(Fmt.rate(s.netDown), systemImage: "arrow.down.circle.fill").foregroundStyle(Palette.down)
                Label(Fmt.rate(s.netUp), systemImage: "arrow.up.circle.fill").foregroundStyle(Palette.up)
                Spacer()
                Label(Fmt.uptime(s.uptime), systemImage: "clock").foregroundStyle(.secondary)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .lineLimit(1)
        }
    }
}

// MARK: - Grande

private struct LargeView: View {
    let s: SystemSnapshot

    var body: some View {
        let g = fourthGauge(s)
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.67percent").foregroundStyle(Palette.cpu)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Monitor de recursos").font(.system(size: 13, weight: .bold))
                    Text(Fmt.shortChipName).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
                UpdatedLabel(date: s.date)
                RefreshButton()
            }

            HStack(spacing: 4) {
                GaugeTile(title: "CPU", value: s.cpuUsage, color: Palette.load(s.cpuUsage, base: Palette.cpu),
                          icon: "cpu", size: 58)
                GaugeTile(title: "RAM", value: s.memory.usage, color: Palette.load(s.memory.usage, base: Palette.memory),
                          icon: "memorychip", size: 58)
                GaugeTile(title: "Disco", value: s.disk.usage, color: Palette.load(s.disk.usage, base: Palette.disk),
                          icon: "internaldrive", size: 58)
                if s.battery != nil {
                    GaugeTile(title: g.title, value: g.value, color: g.color, icon: g.icon, size: 58)
                }
            }

            // Núcleos
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Núcleos").font(.system(size: 10, weight: .semibold))
                    Spacer()
                    Text("Usuario \(Fmt.percent(s.cpuUser)) · Sistema \(Fmt.percent(s.cpuSystem))")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
                CoreBars(cores: s.coreUsages, spacing: 2.5)
                    .frame(height: 30)
            }

            // Memoria
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Memoria").font(.system(size: 10, weight: .semibold))
                    Spacer()
                    Text("\(Fmt.bytes(s.memory.used)) de \(Fmt.bytes(s.memory.total))")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
                MemoryBreakdownBar(memory: s.memory, height: 7)
                HStack(spacing: 10) {
                    legend("Apps", Fmt.bytes(s.memory.app), Palette.memory)
                    legend("Fija", Fmt.bytes(s.memory.wired), Color(red: 0.93, green: 0.36, blue: 0.62))
                    legend("Comprimida", Fmt.bytes(s.memory.compressed), Color(red: 0.98, green: 0.75, blue: 0.14))
                }
            }

            // Detalles
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                GridRow {
                    detail("arrow.down.circle.fill", Palette.down, "Descarga", Fmt.rate(s.netDown))
                    detail("arrow.up.circle.fill", Palette.up, "Subida", Fmt.rate(s.netUp))
                }
                GridRow {
                    detail("internaldrive.fill", Palette.disk, "Disco libre", Fmt.diskBytes(s.disk.available))
                    detail("clock.fill", .secondary, "Encendido", Fmt.uptime(s.uptime))
                }
                GridRow {
                    detail("thermometer.medium", s.thermal == .nominal ? Palette.battery : Palette.warning,
                           "Térmico", Fmt.thermal(s.thermal))
                    detail("chart.line.uptrend.xyaxis", .secondary, "Carga media",
                           s.loadAverage.first.map { String(format: "%.2f", $0) } ?? "—")
                }
            }
        }
    }

    private func legend(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text("\(title) \(value)").font(.system(size: 8.5)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func detail(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10)).foregroundStyle(color).frame(width: 13)
            Text(title).font(.system(size: 9.5)).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(value).font(.system(size: 9.5, weight: .semibold)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Datos de vista previa

extension SystemSnapshot {
    static let preview = SystemSnapshot(
        date: .now, cpuUsage: 0.34, cpuUser: 0.22, cpuSystem: 0.12,
        coreUsages: [0.62, 0.48, 0.35, 0.3, 0.22, 0.15, 0.4, 0.28, 0.1, 0.05],
        memory: MemoryInfo(total: 16 << 30, app: 7 << 30, wired: 2 << 30, compressed: 1 << 30, cached: 3 << 30, swapUsed: 0),
        disk: DiskInfo(total: 512_000_000_000, available: 180_000_000_000),
        netDown: 1_250_000, netUp: 85_000,
        battery: BatteryInfo(level: 0.82, isCharging: false, onAC: false, minutesRemaining: 312),
        uptime: 3 * 86_400 + 5 * 3600, loadAverage: [2.1, 2.4, 2.2], thermal: .nominal, cpuName: "Apple M3")
}

#Preview(as: .systemLarge) {
    MonitorWidget()
} timeline: {
    MonitorEntry(date: .now, snapshot: .preview)
}
