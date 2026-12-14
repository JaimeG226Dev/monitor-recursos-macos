import SwiftUI
import Charts

struct DashboardView: View {
    let monitor: LiveMonitor

    var body: some View {
        let s = monitor.snapshot
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(s)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                    MetricCard(title: "CPU", icon: "cpu", value: s.cpuUsage,
                               color: Palette.load(s.cpuUsage, base: Palette.cpu),
                               lines: [("Usuario", Fmt.percent(s.cpuUser)),
                                       ("Sistema", Fmt.percent(s.cpuSystem)),
                                       ("Núcleos", "\(s.coreUsages.count)")],
                               history: monitor.cpuHistory)
                    MetricCard(title: "Memoria", icon: "memorychip", value: s.memory.usage,
                               color: Palette.load(s.memory.usage, base: Palette.memory),
                               lines: [("En uso", "\(Fmt.bytes(s.memory.used)) / \(Fmt.bytes(s.memory.total))"),
                                       ("Caché", Fmt.bytes(s.memory.cached)),
                                       ("Swap", Fmt.bytes(s.memory.swapUsed))],
                               history: monitor.memHistory)
                }

                card {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Uso por núcleo", icon: "square.grid.3x3.fill")
                        CoreBars(cores: s.coreUsages, spacing: 4).frame(height: 70)
                        HStack {
                            ForEach(Array(s.coreUsages.enumerated()), id: \.offset) { i, v in
                                Text("\(Int(v * 100))")
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }

                card {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Desglose de memoria", icon: "memorychip.fill")
                        MemoryBreakdownBar(memory: s.memory, height: 12)
                        HStack(spacing: 18) {
                            legend("Apps", Fmt.bytes(s.memory.app), Palette.memory)
                            legend("Fija", Fmt.bytes(s.memory.wired), Color(red: 0.93, green: 0.36, blue: 0.62))
                            legend("Comprimida", Fmt.bytes(s.memory.compressed), Color(red: 0.98, green: 0.75, blue: 0.14))
                            legend("Libre", Fmt.bytes(s.memory.total > s.memory.used ? s.memory.total - s.memory.used : 0), .white.opacity(0.3))
                        }
                    }
                }

                card {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            sectionTitle("Red", icon: "network")
                            Spacer()
                            Label(Fmt.rate(s.netDown), systemImage: "arrow.down").foregroundStyle(Palette.down)
                            Label(Fmt.rate(s.netUp), systemImage: "arrow.up").foregroundStyle(Palette.up)
                        }
                        .font(.callout.weight(.semibold).monospacedDigit())
                        Chart {
                            ForEach(monitor.downHistory) { p in
                                AreaMark(x: .value("t", p.id), y: .value("Bajada", p.value), series: .value("s", "Bajada"))
                                    .foregroundStyle(Palette.down.opacity(0.25))
                                    .interpolationMethod(.monotone)
                                LineMark(x: .value("t", p.id), y: .value("Bajada", p.value), series: .value("s", "Bajada"))
                                    .foregroundStyle(Palette.down)
                                    .interpolationMethod(.monotone)
                            }
                            ForEach(monitor.upHistory) { p in
                                LineMark(x: .value("t", p.id), y: .value("Subida", p.value), series: .value("s", "Subida"))
                                    .foregroundStyle(Palette.up)
                                    .interpolationMethod(.monotone)
                            }
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis {
                            AxisMarks(position: .trailing) { v in
                                AxisGridLine().foregroundStyle(.white.opacity(0.08))
                                AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.rate(d)).font(.caption2) } }
                            }
                        }
                        .frame(height: 110)
                    }
                }

                HStack(spacing: 16) {
                    card {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionTitle("Disco", icon: "internaldrive.fill")
                            LinearMeter(value: s.disk.usage, color: Palette.load(s.disk.usage, base: Palette.disk), height: 10)
                            Text("\(Fmt.diskBytes(s.disk.used)) usados de \(Fmt.diskBytes(s.disk.total))")
                                .font(.callout)
                            Text("\(Fmt.diskBytes(s.disk.available)) disponibles")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    card {
                        VStack(alignment: .leading, spacing: 10) {
                            if let b = s.battery {
                                sectionTitle("Batería", icon: b.isCharging ? "battery.100.bolt" : "battery.75")
                                LinearMeter(value: b.level, color: Palette.batteryColor(b), height: 10)
                                Text("\(Fmt.percent(b.level)) · \(b.isCharging ? "Cargando" : (b.onAC ? "Conectado a corriente" : "Con batería"))")
                                    .font(.callout)
                                Text(b.minutesRemaining.map { (b.isCharging ? "Carga completa en " : "Quedan ") + Fmt.minutes($0) } ?? "Calculando tiempo…")
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                sectionTitle("Energía", icon: "powerplug.fill")
                                Text("Mac sin batería").font(.callout)
                                Text("Conectado a corriente").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                widgetHint
            }
            .padding(20)
        }
        .background(Palette.background)
    }

    // MARK: - Piezas

    private func header(_ s: SystemSnapshot) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Palette.cpu.gradient)
                .frame(width: 48, height: 48)
                .background(Palette.cpu.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Monitor de Recursos").font(.title2.bold())
                Text("\(s.cpuName) · \(Fmt.bytes(s.memory.total)) de memoria")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Label("Encendido \(Fmt.uptime(s.uptime))", systemImage: "clock")
                Label("Térmico: \(Fmt.thermal(s.thermal))", systemImage: "thermometer.medium")
                    .foregroundStyle(s.thermal == .nominal ? Color.secondary : Palette.warning)
                if s.loadAverage.count == 3 {
                    Text(String(format: "Carga: %.2f  %.2f  %.2f", s.loadAverage[0], s.loadAverage[1], s.loadAverage[2]))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var widgetHint: some View {
        card {
            HStack(spacing: 12) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.title2)
                    .foregroundStyle(Palette.memory)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Añade el widget").font(.headline)
                    Text("Clic derecho en el escritorio → «Editar widgets…» → busca «Monitor de recursos» y arrástralo. Disponible en tamaño pequeño, mediano y grande.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func sectionTitle(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon).font(.headline)
    }

    private func legend(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.caption.weight(.semibold)).monospacedDigit()
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.07)))
    }
}

struct MetricCard: View {
    let title: String
    let icon: String
    let value: Double
    let color: Color
    let lines: [(String, String)]
    let history: [HistoryPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                RingGauge(value: value, color: color, lineWidth: 9, fontSize: 18)
                    .frame(width: 86, height: 86)
                    .animation(.smooth, value: value)
                VStack(alignment: .leading, spacing: 5) {
                    Label(title, systemImage: icon).font(.headline)
                    ForEach(lines, id: \.0) { line in
                        HStack {
                            Text(line.0).foregroundStyle(.secondary)
                            Spacer()
                            Text(line.1).monospacedDigit()
                        }
                        .font(.caption)
                    }
                }
            }
            Chart(history) { p in
                AreaMark(x: .value("t", p.id), y: .value("Uso", p.value))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", p.id), y: .value("Uso", p.value))
                    .foregroundStyle(color)
                    .interpolationMethod(.monotone)
            }
            .chartYScale(domain: 0...1)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 60)
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.07)))
    }
}
