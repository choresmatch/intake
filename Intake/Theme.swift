import SwiftUI

/// Light, soft palette: beige canvas, cream and petal-pink pastel cards, green as the secondary accent.
enum Theme {
    // Surfaces
    static let canvas = Color(hex: 0xF9F4EA)        // warm beige background
    static let surface = Color(hex: 0xFFFDF8)       // cream card
    static let surfaceSoft = Color(hex: 0xF0E9DD)   // deeper beige card / tiles
    static let petal = Color(hex: 0xF2E1DF)         // Pantone Petal Pink
    static let petalDeep = Color(hex: 0xE2C5C0)

    // Accent (secondary)
    static let green = Color(hex: 0x4FE01A)         // bright green
    static let greenDeep = Color(hex: 0x2E8A0C)     // readable green for icons and text
    static let greenSoft = Color(hex: 0xE2F8D2)

    // Type
    static let text = Color(hex: 0x2A2622)
    static let muted = Color(hex: 0x8B8279)
    static let onAccent = Color(hex: 0x10200A)

    static let hairline = Color(hex: 0x2A2622).opacity(0.07)
    static let warning = Color(hex: 0xC4593A)
}

/// One set of fast, smooth animations used across the app.
enum Motion {
    /// Taps, toggles and selections.
    static let quick = Animation.snappy(duration: 0.2)
    /// Screen and state changes.
    static let smooth = Animation.smooth(duration: 0.28)
    /// Charts, rings and numbers filling in.
    static let fill = Animation.smooth(duration: 0.55)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Cards

enum CardTone { case cream, soft, petal }

struct CardBackground: ViewModifier {
    var radius: CGFloat = 28
    var tone: CardTone = .cream

    func body(content: Content) -> some View {
        content
            .background(fill, in: .rect(cornerRadius: radius, style: .continuous))
            .shadow(color: tone == .soft ? .clear : Theme.text.opacity(0.05), radius: 18, y: 8)
    }

    private var fill: AnyShapeStyle {
        switch tone {
        case .cream: AnyShapeStyle(Theme.surface)
        case .soft: AnyShapeStyle(Theme.surfaceSoft)
        case .petal: AnyShapeStyle(LinearGradient(colors: [Theme.petal, Theme.petalDeep],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}

extension View {
    func card(radius: CGFloat = 28, tone: CardTone = .cream) -> some View {
        modifier(CardBackground(radius: radius, tone: tone))
    }
}

// MARK: - Buttons

/// Main call to action: green pill with dark text.
struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent.opacity(enabled ? 1 : 0.5))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Theme.green.opacity(enabled ? 1 : 0.35), in: .capsule)
            .shadow(color: Theme.green.opacity(configuration.isPressed ? 0.1 : 0.28), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// Quiet secondary action: cream pill with dark text.
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.surfaceSoft, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

// MARK: - Small pieces

/// Small uppercase label, like "SKIN" or "ENERGY" on a card.
struct CardLabel: View {
    let text: String
    var color: Color = Theme.muted
    init(_ text: String, color: Color = Theme.muted) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.medium))
            .tracking(0.8)
            .foregroundStyle(color)
    }
}

/// Rounded square holding a symbol, used for arrows and row icons.
struct IconTile: View {
    let systemName: String
    var size: CGFloat = 52
    var fill: Color = Theme.surface
    var tint: Color = Theme.text
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.34, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(fill, in: .rect(cornerRadius: size * 0.36, style: .continuous))
    }
}

/// Round badge for a card corner (heart, bolt).
struct CornerBadge: View {
    let systemName: String
    var fill: Color = Color.white.opacity(0.45)
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.text)
            .frame(width: 36, height: 36)
            .background(fill, in: .circle)
    }
}

/// Thin vertical bars, like the reference "energy" sparkline.
struct MiniBars: View {
    let values: [Double]
    var highlight: Int? = nil
    var color: Color = Theme.text

    var body: some View {
        GeometryReader { geo in
            let maxV = max(values.max() ?? 1, 0.0001)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    Capsule()
                        .fill(i == highlight ? Theme.green : color.opacity(0.55))
                        .frame(width: i == highlight ? 3 : 1.6, height: max(4, geo.size.height * v / maxV))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Stepped line, like the reference "mood" chart.
struct StepLine: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count > 1 else {
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return p
        }
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let span = max(hi - lo, 1)
        let step = rect.width / CGFloat(values.count)
        func y(_ v: Double) -> CGFloat { rect.maxY - CGFloat((v - lo) / span) * rect.height }
        p.move(to: CGPoint(x: rect.minX, y: y(values[0])))
        for (i, v) in values.enumerated() {
            let x0 = rect.minX + CGFloat(i) * step
            p.addLine(to: CGPoint(x: x0, y: y(v)))
            p.addLine(to: CGPoint(x: x0 + step, y: y(v)))
        }
        return p
    }
}

/// The face and body line drawings, tinted to the palette.
struct LineArt: View {
    let name: String
    var color: Color = Theme.greenDeep
    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(color)
    }
}

struct ScoreRing: View {
    let score: Int
    var lineWidth: CGFloat = 18
    var label: String = "Skin score"
    @State private var progress: Double = 0

    var body: some View {
        ZStack {
            Circle().fill(Theme.surface)
                .shadow(color: Theme.text.opacity(0.05), radius: 20, y: 8)
            Circle().stroke(Theme.petal, lineWidth: lineWidth)
                .padding(lineWidth / 2 + 10)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.green, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(lineWidth / 2 + 10)
            VStack(spacing: 0) {
                CardLabel(label)
                Text("\(score)")
                    .font(.system(size: 68, weight: .light))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
            }
        }
        .onAppear {
            withAnimation(Motion.fill.delay(0.05)) {
                progress = Double(score) / 100
            }
        }
    }
}
