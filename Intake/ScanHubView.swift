import SwiftUI

struct ScanHubView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router

    private var history: [ScanRecord] { store.scans.sorted { $0.date > $1.date } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        ScanTile(title: "Face", subtitle: "Skin & acne", image: "face_line", tone: .petal) { router.activeScan = .face }
                        ScanTile(title: "Body", subtitle: "Gain or lose", image: "body_line", tone: .cream) { router.activeScan = .body }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    if history.isEmpty {
                        VStack(spacing: 10) {
                            IconTile(systemName: "viewfinder", size: 56, fill: Theme.petal, tint: Theme.text)
                            Text("No scans yet")
                                .font(.headline.weight(.medium))
                                .foregroundStyle(Theme.text)
                            Text("Your scans show up here so you can see change over time.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .listRowBackground(Theme.surface)
                    } else {
                        ForEach(history) { scan in
                            NavigationLink(value: scan) {
                                HistoryRow(scan: scan)
                            }
                            .listRowBackground(Theme.surface)
                            .listRowSeparatorTint(Theme.hairline)
                        }
                        .onDelete { offsets in
                            for i in offsets { store.deleteScan(history[i]) }
                        }
                    }
                } header: {
                    CardLabel("History")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Scan")
            .navigationDestination(for: ScanRecord.self) { scan in
                ScanResultView(scan: scan)
            }
        }
    }
}

private struct ScanTile: View {
    let title: String
    let subtitle: String
    let image: String
    let tone: CardTone
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CardLabel(title, color: Theme.text.opacity(0.6))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .frame(width: 34, height: 34)
                        .background(tone == .petal ? Color.white.opacity(0.45) : Theme.surfaceSoft, in: .circle)
                }
                LineArt(name: image, color: tone == .petal ? Theme.text.opacity(0.5) : Theme.greenDeep)
                    .frame(height: 112)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                Text("\(title) scan")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.text)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text.opacity(0.55))
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 30, tone: tone)
        }
        .buttonStyle(PressableStyle())
    }
}

private struct HistoryRow: View {
    @Environment(AppStore.self) private var store
    let scan: ScanRecord

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let img = store.image(named: scan.imageFile) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Image(systemName: scan.kind == .face ? "face.smiling" : "figure.stand")
                        .foregroundStyle(Theme.greenDeep)
                }
            }
            .frame(width: 52, height: 52)
            .background(Theme.surfaceSoft)
            .clipShape(.rect(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(scan.kind.title)
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Theme.text)
                Text(scan.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text("\(scan.score)")
                .font(.title3.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(scan.kind == .face ? Theme.petal : Theme.greenSoft, in: .capsule)
        }
        .padding(.vertical, 4)
    }
}
