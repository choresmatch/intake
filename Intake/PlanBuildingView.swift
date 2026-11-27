import SwiftUI
import Combine

// MARK: - Building your plan

/// Full-screen progress page shown while the AI composes a personal plan from
/// the scans, the questionnaire answers and the founder's science notes.
struct PlanBuildingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0
    @State private var spinning = false

    var title = "Building your personal plan"
    var subtitle = "Scans, answers and science, checked together."
    var stages = [
        "Reading your scans",
        "Checking your goals and answers",
        "Blending the science notes",
        "Composing your 7 days",
    ]
    private let tick = Timer.publish(every: 2.4, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            Circle().fill(Theme.petal).frame(width: 420, height: 420).blur(radius: 90).offset(y: -280)
            Circle().fill(Theme.greenSoft).frame(width: 320, height: 320).blur(radius: 90).offset(y: 320)

            VStack(spacing: 26) {
                ring

                VStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }

                stageList

                if stage == stages.count - 1 {
                    Text("Putting the finishing touches…")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.greenDeep)
                        .transition(.opacity)
                }
            }
            .padding(28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .animation(Motion.quick, value: stage)
        }
        .onReceive(tick) { _ in stage = min(stage + 1, stages.count - 1) }
        .onAppear { spinning = true }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Theme.text.opacity(0.08), lineWidth: 4)
                .frame(width: 128, height: 128)
            Circle()
                .trim(from: 0.1, to: 0.75)
                .stroke(Theme.green, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [1, 10]))
                .frame(width: 128, height: 128)
                .rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
                .animation(.linear(duration: 4).repeatForever(autoreverses: false), value: spinning)
            IconTile(systemName: "fork.knife", size: 84, fill: Theme.surface, tint: Theme.greenDeep)
        }
        .shadow(color: Theme.text.opacity(0.07), radius: 24, y: 10)
    }

    private var stageList: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(stages.enumerated()), id: \.offset) { index, name in
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .strokeBorder(Theme.text.opacity(0.15), lineWidth: 1.5)
                        if index < stage {
                            Circle().fill(Theme.green)
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.onAccent)
                        } else if index == stage {
                            Circle()
                                .strokeBorder(Theme.green, lineWidth: 2)
                                .background(Circle().fill(Theme.green.opacity(0.2)))
                                .padding(3)
                        }
                    }
                    .frame(width: 26, height: 26)

                    Text(name)
                        .font(.headline.weight(index <= stage ? .semibold : .regular))
                        .foregroundStyle(index <= stage ? Theme.text : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 28)
    }
}

// MARK: - Confetti

/// A one-shot burst of confetti falling over the whole screen.
struct ConfettiBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let start = Date().timeIntervalSinceReferenceDate

    private struct Piece: Identifiable {
        let id: Int
        let relativeX: Double
        let delay: Double
        let fall: Double
        let sway: Double
        let spin: Double
        let side: Double
        let color: Color
        let round: Bool
    }

    private static let colors: [Color] = [
        Theme.green, Theme.petalDeep, Color(hex: 0xF8D3BC), Color(hex: 0xF6C445), Theme.greenSoft,
    ]

    private let pieces: [Piece] = {
        var g = SystemRandomNumberGenerator()
        return (0..<80).map { i in
            Piece(id: i,
                  relativeX: .random(in: 0.04...0.96, using: &g),
                  delay: .random(in: 0...0.5, using: &g),
                  fall: .random(in: 1.6...2.5, using: &g),
                  sway: .random(in: 18...55, using: &g),
                  spin: .random(in: 2...5, using: &g) * (Bool.random(using: &g) ? 1 : -1),
                  side: .random(in: 7...13, using: &g),
                  color: Self.colors.randomElement(using: &g)!,
                  round: Bool.random(using: &g))
        }
    }()

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    let t = now - start
                    for piece in pieces {
                        let local = t - piece.delay
                        guard local > 0, local < piece.fall else { continue }
                        let progress = local / piece.fall
                        let x = piece.relativeX * size.width + CGFloat(sin(local * 2.2 + Double(piece.id))) * piece.sway
                        let y = -24 + CGFloat(progress) * (size.height + 60)
                        var pieceContext = context
                        pieceContext.translateBy(x: x, y: y)
                        pieceContext.rotate(by: .radians(local * piece.spin))
                        pieceContext.opacity = 1 - max(0, progress - 0.75) / 0.25
                        let rect = CGRect(x: -piece.side / 2, y: -piece.side / 4,
                                          width: piece.side, height: piece.side / 2)
                        if piece.round {
                            pieceContext.fill(Path(ellipseIn: rect), with: .color(piece.color))
                        } else {
                            pieceContext.fill(Path(rect), with: .color(piece.color))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .ignoresSafeArea()
        }
    }
}
