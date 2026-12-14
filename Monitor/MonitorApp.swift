import SwiftUI
import WidgetKit
import Observation

@main
struct MonitorApp: App {
    @State private var monitor = LiveMonitor()

    var body: some Scene {
        Window("Monitor de Recursos", id: "main") {
            DashboardView(monitor: monitor)
                .frame(minWidth: 680, minHeight: 600)
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 760, height: 680)
        .defaultLaunchBehavior(.suppressed) // no abrir ventana al arrancar

        MenuBarExtra {
            MenuBarPanel(monitor: monitor)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Monitor en vivo

struct HistoryPoint: Identifiable {
    let id: Int
    let value: Double
}

@Observable
final class LiveMonitor {
    private(set) var snapshot: SystemSnapshot
    private(set) var cpuHistory: [HistoryPoint] = []
    private(set) var memHistory: [HistoryPoint] = []
    private(set) var downHistory: [HistoryPoint] = []
    private(set) var upHistory: [HistoryPoint] = []

    static let historyLength = 60

    @ObservationIgnored private let sampler = SystemSampler()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private var lastWidgetReload = Date.distantPast

    init() {
        _ = sampler.sample()
        snapshot = sampler.sample()
        start()
    }

    private func start() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func update() {
        let s = sampler.sample()
        snapshot = s
        tick += 1
        append(&cpuHistory, s.cpuUsage)
        append(&memHistory, s.memory.usage)
        append(&downHistory, s.netDown)
        append(&upHistory, s.netUp)

        // Mientras la app está abierta, pide al widget que se refresque cada 2 min
        if Date().timeIntervalSince(lastWidgetReload) > 120 {
            lastWidgetReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func append(_ array: inout [HistoryPoint], _ value: Double) {
        array.append(HistoryPoint(id: tick, value: value))
        if array.count > Self.historyLength { array.removeFirst(array.count - Self.historyLength) }
    }
}

// MARK: - Barra de menús

struct MenuBarLabel: View {
    let monitor: LiveMonitor

    var body: some View {
        let s = monitor.snapshot
        // La barra de menús solo admite imagen + texto sencillos
        Image(systemName: "gauge.with.dots.needle.33percent")
        Text("\(Int(s.cpuUsage * 100))% · \(Int(s.memory.usage * 100))%")
            .monospacedDigit()
    }
}

struct MenuBarPanel: View {
    let monitor: LiveMonitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = monitor.snapshot
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Monitor de recursos").font(.headline)
                Spacer()
                Text(Fmt.shortChipName).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                panelGauge("CPU", s.cpuUsage, Palette.load(s.cpuUsage, base: Palette.cpu))
                panelGauge("RAM", s.memory.usage, Palette.load(s.memory.usage, base: Palette.memory))
                panelGauge("Disco", s.disk.usage, Palette.load(s.disk.usage, base: Palette.disk))
                if let b = s.battery {
                    panelGauge(b.isCharging ? "Cargando" : "Batería", b.level, Palette.batteryColor(b))
                }
            }
            CoreBars(cores: s.coreUsages).frame(height: 36)
            HStack {
                Label(Fmt.rate(s.netDown), systemImage: "arrow.down.circle.fill").foregroundStyle(Palette.down)
                Spacer()
                Label(Fmt.rate(s.netUp), systemImage: "arrow.up.circle.fill").foregroundStyle(Palette.up)
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            Divider()
            HStack {
                Button("Abrir panel completo") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Salir") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
        .padding(16)
        .frame(width: 320)
        .background(Palette.background)
    }

    private func panelGauge(_ title: String, _ v: Double, _ color: Color) -> some View {
        VStack(spacing: 4) {
            RingGauge(value: v, color: color, lineWidth: 6, fontSize: 12).frame(width: 54, height: 54)
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
