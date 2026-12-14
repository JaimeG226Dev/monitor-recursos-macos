import SwiftUI

enum Palette {
    static let cpu = Color(red: 0.23, green: 0.51, blue: 0.96)      // azul
    static let memory = Color(red: 0.66, green: 0.33, blue: 0.97)   // violeta
    static let disk = Color(red: 0.08, green: 0.72, blue: 0.65)     // turquesa
    static let battery = Color(red: 0.19, green: 0.78, blue: 0.35)  // verde
    static let down = Color(red: 0.05, green: 0.65, blue: 0.91)
    static let up = Color(red: 0.98, green: 0.45, blue: 0.09)
    static let warning = Color(red: 0.98, green: 0.62, blue: 0.04)
    static let danger = Color(red: 0.94, green: 0.27, blue: 0.27)

    static let background = LinearGradient(
        colors: [Color(red: 0.09, green: 0.10, blue: 0.16), Color(red: 0.05, green: 0.06, blue: 0.10)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Cambia a naranja/rojo cuando el uso es alto
    static func load(_ value: Double, base: Color) -> Color {
        if value >= 0.9 { return danger }
        if value >= 0.75 { return warning }
        return base
    }

    /// Para la batería: poca carga = alerta
    static func batteryColor(_ b: BatteryInfo) -> Color {
        if b.isCharging || b.onAC { return battery }
        if b.level <= 0.1 { return danger }
        if b.level <= 0.2 { return warning }
        return battery
    }
}

struct RingGauge: View {
    let value: Double
    let color: Color
    var lineWidth: CGFloat = 7
    var fontSize: CGFloat = 14
    var icon: String? = nil
    var text: String? = nil

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(value, 0.005), 1))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.65), color], center: .center,
                                    startAngle: .degrees(0), endAngle: .degrees(360 * max(value, 0.01))),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: fontSize * 0.7, weight: .semibold))
                        .foregroundStyle(color)
                }
                Text(text ?? "\(Int((value * 100).rounded()))%")
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .padding(lineWidth)
        }
    }
}

struct LinearMeter: View {
    let value: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color.gradient)
                    .frame(width: max(height, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

/// Barra segmentada de memoria: app / fija / comprimida
struct MemoryBreakdownBar: View {
    let memory: MemoryInfo
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let total = Double(max(memory.total, 1))
            HStack(spacing: 2) {
                segment(memory.app, total, geo.size.width, Palette.memory)
                segment(memory.wired, total, geo.size.width, Color(red: 0.93, green: 0.36, blue: 0.62))
                segment(memory.compressed, total, geo.size.width, Color(red: 0.98, green: 0.75, blue: 0.14))
                Spacer(minLength: 0)
            }
            .background(Capsule().fill(Color.white.opacity(0.1)))
            .clipShape(Capsule())
        }
        .frame(height: height)
    }

    private func segment(_ v: UInt64, _ total: Double, _ width: CGFloat, _ color: Color) -> some View {
        Rectangle().fill(color).frame(width: max(0, width * Double(v) / total - 2))
    }
}

/// Barras verticales de uso por núcleo
struct CoreBars: View {
    let cores: [Double]
    var spacing: CGFloat = 3

    var body: some View {
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(Array(cores.enumerated()), id: \.offset) { _, v in
                GeometryReader { geo in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Palette.load(v, base: Palette.cpu).gradient)
                            .frame(height: max(2, geo.size.height * v))
                    }
                    .background(RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.08)))
                }
            }
        }
    }
}
