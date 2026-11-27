import SwiftUI

nonisolated enum HexColor {
    /// "#A1B2C3" or "A1B2C3" -> 0xA1B2C3; nil when it isn't a 6-digit hex colour.
    static func parse(_ text: String) -> UInt32? {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 else { return nil }
        return UInt32(s, radix: 16)
    }
}

/// The colours that suit this face, from the face scan.
struct ColorPaletteCard: View {
    let palette: FacePalette
    @State private var selected: ColorSwatch?
    @State private var shareImage: Image?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel("Colours that suit you")
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    tag(palette.season, filled: true)
                    tag("\(palette.undertone) undertone", filled: false)
                }

                Text(palette.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(palette.best) { swatch in
                        Button { selected = swatch } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(color(swatch))
                                    .frame(width: 52, height: 52)
                                    .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                                    .overlay {
                                        if selected == swatch {
                                            Circle().strokeBorder(Theme.text, lineWidth: 2).padding(-4)
                                        }
                                    }
                                Text(swatch.name)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(swatch.name)
                    }
                }

                if let selected, let use = selected.use, !use.isEmpty {
                    Text("\(selected.name): \(use)")
                        .font(.footnote)
                        .foregroundStyle(Theme.text)
                        .transition(.opacity)
                }

                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("My colour palette", image: shareImage)) {
                        Label("Share my colours", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.surfaceSoft, in: .capsule)
                    }
                }

                if !palette.avoid.isEmpty {
                    Divider().overlay(Theme.hairline)
                    Text("Keep away from your face")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(palette.avoid) { swatch in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(color(swatch))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                                Text(swatch.name)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text)
                                if let use = swatch.use, !use.isEmpty {
                                    Text("· \(use)")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .padding(18)
            .card(radius: 26)
            .animation(Motion.quick, value: selected)
        }
        .task(id: palette) { renderShareImage() }
    }

    /// A story-sized poster of the palette, made on the phone (nothing is uploaded).
    private func renderShareImage() {
        let renderer = ImageRenderer(content: PalettePoster(palette: palette))
        renderer.scale = 3
        if let ui = renderer.uiImage { shareImage = Image(uiImage: ui) }
    }

    private func color(_ swatch: ColorSwatch) -> Color {
        Color(hex: HexColor.parse(swatch.hex) ?? 0xCCCCCC)
    }

    private func tag(_ text: String, filled: Bool) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(filled ? Theme.canvas : Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(filled ? Theme.text : Theme.surfaceSoft, in: .capsule)
    }
}

/// The shareable image: 9:16, sized for stories.
struct PalettePoster: View {
    let palette: FacePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("MY COLOURS")
                .font(.system(size: 13, weight: .bold))
                .tracking(2)
                .foregroundStyle(Theme.greenDeep)
            Text(palette.season)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Theme.text)
            Text("\(palette.undertone) undertone")
                .font(.system(size: 17))
                .foregroundStyle(Theme.muted)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2), spacing: 14) {
                ForEach(palette.best) { swatch in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(hex: HexColor.parse(swatch.hex) ?? 0xCCCCCC))
                            .frame(width: 54, height: 54)
                        Text(swatch.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.text)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.top, 8)

            Spacer(minLength: 0)
            Text("Scanned with Intake")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(32)
        .frame(width: 360, height: 640, alignment: .topLeading)
        .background(Theme.canvas)
    }
}
