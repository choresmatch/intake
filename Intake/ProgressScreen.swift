import SwiftUI
import Charts

struct ProgressScreen: View {
    @Environment(AppStore.self) private var store
    @State private var showLog = false

    private var change: Double? {
        let w = store.sortedWeights
        guard let first = w.first, let last = w.last, w.count > 1 else { return nil }
        return last.kg - first.kg
    }

    private var goalText: String {
        let p = store.profile
        switch p.goal {
        case .maintain: return "Goal: stay & tone"
        default: return "Goal: \(p.goal.short) \(Int(p.targetChangeKg)) kg"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Group {
                            if let change {
                                Text(String(format: "%@%.1f kg", change > 0 ? "+" : "", change))
                                    .contentTransition(.numericText())
                            } else if let w = store.currentWeight {
                                Text(String(format: "%.1f kg", w))
                            } else {
                                Text("— kg")
                            }
                        }
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(Theme.text)
                        Text(goalText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.greenDeep)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.greenSoft, in: .capsule)
                    }

                    weightChart

                    ProofCard()

                    adherence

                    if let face = skinTrend { face }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showLog = true } label: { Label("Log weight", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showLog) {
                LogWeightSheet()
                    .presentationDetents([.height(320)])
            }
        }
    }

    @ViewBuilder
    private var weightChart: some View {
        let entries = store.sortedWeights
        VStack(alignment: .leading, spacing: 12) {
            CardLabel("Weight")
            if entries.count >= 2 {
                let values = entries.map(\.kg)
                let lo = (values.min() ?? 0) - 2
                let hi = (values.max() ?? 0) + 2
                Chart(entries) { e in
                    LineMark(x: .value("Date", e.date), y: .value("kg", e.kg))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Theme.greenDeep)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    PointMark(x: .value("Date", e.date), y: .value("kg", e.kg))
                        .foregroundStyle(Theme.green)
                    AreaMark(x: .value("Date", e.date), yStart: .value("lo", lo), yEnd: .value("kg", e.kg))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [Theme.green.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
                }
                .chartYScale(domain: lo...hi)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day()).foregroundStyle(Theme.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Theme.hairline)
                        AxisValueLabel().foregroundStyle(Theme.muted)
                    }
                }
                .frame(height: 190)
            } else {
                VStack(spacing: 10) {
                    IconTile(systemName: "scalemass", size: 52, fill: Theme.greenSoft, tint: Theme.greenDeep)
                    Text(entries.isEmpty ? "Log your weight to start the chart" : "Log again on another day to see your trend")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button("Log weight") { showLog = true }
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 190)
            }
        }
        .padding(18)
        .card(radius: 30)
    }

    private var adherence: some View {
        let value = store.plan?.adherence ?? 0
        return VStack(alignment: .leading, spacing: 14) {
            CardLabel("Plan followed")
            Text(store.plan == nil ? "No plan yet" : "\(Int(value * 100))%")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(Theme.text)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceSoft)
                    Capsule().fill(Theme.green)
                        .frame(width: max(12, geo.size.width * value))
                }
            }
            .frame(height: 12)
            .animation(Motion.fill, value: value)
        }
        .padding(20)
        .card(radius: 30)
    }

    private var skinTrend: AnyView? {
        let faces = store.scans.filter { $0.kind == .face }.sorted { $0.date < $1.date }
        guard let last = faces.last else { return nil }
        let first = faces.first!
        let delta = last.score - first.score
        return AnyView(
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    CardLabel("Skin score", color: Theme.text.opacity(0.6))
                    Text("\(last.score)").font(.system(size: 34, weight: .regular)).foregroundStyle(Theme.text)
                }
                Spacer()
                if faces.count > 1 {
                    Label("\(delta >= 0 ? "+" : "")\(delta) since first scan", systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(delta >= 0 ? Theme.greenDeep : Theme.warning)
                }
            }
            .padding(20)
            .card(radius: 30, tone: .petal)
        )
    }
}

// MARK: - Before / after proof

private struct ProofCard: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var kind: ScanKind = .face
    @State private var didPickDefault = false

    private var scans: [ScanRecord] {
        store.scans.filter { $0.kind == kind }.sorted { $0.date < $1.date }
    }

    var body: some View {
        let list = scans
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                CardLabel("Before & after")
                Spacer()
                Picker("Scan type", selection: $kind) {
                    Text("Face").tag(ScanKind.face)
                    Text("Body").tag(ScanKind.body)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }

            if let first = list.first, let last = list.last, list.count > 1 {
                CompareSlider(before: store.image(named: first.imageFile),
                              after: store.image(named: last.imageFile),
                              kind: kind,
                              beforeLabel: first.date.formatted(.dateTime.month(.abbreviated).day()),
                              afterLabel: last.date.formatted(.dateTime.month(.abbreviated).day()))
                scoreDelta(first: first, last: last)
                proofLines(first: first, last: last)
            } else if let only = list.first {
                CompareSlider(before: store.image(named: only.imageFile), after: nil, kind: kind,
                              beforeLabel: only.date.formatted(.dateTime.month(.abbreviated).day()),
                              afterLabel: "Next")
                singleState(only)
            } else {
                emptyState
            }
        }
        .padding(18)
        .card(radius: 30)
        .animation(Motion.smooth, value: kind)
        .sensoryFeedback(.selection, trigger: kind)
        .onAppear {
            guard !didPickDefault else { return }
            didPickDefault = true
            if store.scans.filter({ $0.kind == .face }).isEmpty, !store.scans.filter({ $0.kind == .body }).isEmpty {
                kind = .body
            }
        }
    }

    private func scoreDelta(first: ScanRecord, last: ScanRecord) -> some View {
        let delta = last.score - first.score
        let days = max(1, Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 1)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(first.score)")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.muted)
            Image(systemName: "arrow.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.muted)
            Text("\(last.score)")
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(Theme.text)
            Text("\(delta >= 0 ? "+" : "")\(delta)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(delta >= 0 ? Theme.greenDeep : Theme.warning)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(delta >= 0 ? Theme.greenSoft : Theme.petal, in: .capsule)
            Spacer(minLength: 0)
            Text("in \(days) day\(days == 1 ? "" : "s")")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private struct ProofLine: Identifiable {
        let id: String
        let icon: String
        let text: String
        let good: Bool
    }

    private func lines(first: ScanRecord, last: ScanRecord) -> [ProofLine] {
        var out: [ProofLine] = []
        if let a = first.metrics, let b = last.metrics {
            var changes: [(String, Int)] = []
            for (key, before) in a {
                guard let after = b[key], before >= 5 else { continue }
                let pct = Int((Double(before - after) / Double(before) * 100).rounded())
                if abs(pct) >= 5 { changes.append((key, pct)) }
            }
            for (key, pct) in changes.sorted(by: { abs($0.1) > abs($1.1) }).prefix(3) {
                let name = key.prefix(1).uppercased() + key.dropFirst()
                out.append(ProofLine(id: "m-\(key)",
                                     icon: pct > 0 ? "arrow.down.right" : "arrow.up.right",
                                     text: pct > 0 ? "\(name) down \(pct)%" : "\(name) up \(-pct)%",
                                     good: pct > 0))
            }
        }
        if kind == .body, let change = weightChange(from: first.date, to: last.date) {
            let goal = last.goal ?? store.profile.goal
            let good: Bool = switch goal {
            case .lose: change < 0
            case .gain: change > 0
            default: abs(change) < 1.5
            }
            out.append(ProofLine(id: "weight", icon: "scalemass",
                                 text: String(format: "Weight %@%.1f kg", change > 0 ? "+" : "", change), good: good))
        }
        let now = Set(last.findings.map { $0.title.lowercased() })
        for f in first.findings where !now.contains(f.title.lowercased()) {
            out.append(ProofLine(id: "f-\(f.title)", icon: "checkmark.circle.fill", text: "No longer flagged: \(f.title)", good: true))
        }
        return Array(out.prefix(6))
    }

    private func weightChange(from start: Date, to end: Date) -> Double? {
        let w = store.sortedWeights
        guard w.count > 1 else { return nil }
        func nearest(_ d: Date) -> WeightEntry? { w.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) } }
        guard let a = nearest(start), let b = nearest(end), a.id != b.id else { return nil }
        return b.kg - a.kg
    }

    @ViewBuilder
    private func proofLines(first: ScanRecord, last: ScanRecord) -> some View {
        let items = lines(first: first, last: last)
        if items.isEmpty {
            Text("Keep scanning weekly: the details show up as changes build.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(item.good ? Theme.greenDeep : Theme.warning)
                            .frame(width: 28, height: 28)
                            .background(item.good ? Theme.greenSoft : Theme.petal, in: .circle)
                        Text(item.text)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                    }
                }
            }
        }
    }

    private func singleState(_ scan: ScanRecord) -> some View {
        let due = Calendar.current.date(byAdding: .day, value: 7, to: scan.date) ?? .now
        let isDue = due <= .now
        return VStack(alignment: .leading, spacing: 12) {
            Text(isDue ? "Your second scan is ready to take." : "Scan again on \(due.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) to see your first change.")
                .font(.subheadline)
                .foregroundStyle(Theme.text)
            if isDue {
                Button { router.activeScan = kind } label: {
                    Label("Take this week's \(kind == .face ? "face" : "body") scan", systemImage: "camera.viewfinder")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            LineArt(name: kind == .face ? "face_line" : "body_line", color: Theme.text.opacity(0.35))
                .frame(height: 120)
            Text("Your first \(kind == .face ? "face" : "body") scan becomes the “before”.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button { router.activeScan = kind } label: {
                Label("Start a \(kind == .face ? "face" : "body") scan", systemImage: "camera.viewfinder")
            }
            .buttonStyle(SoftButtonStyle())
        }
        .frame(maxWidth: .infinity)
    }
}

/// Drag the handle to reveal "after" over "before".
private struct CompareSlider: View {
    let before: UIImage?
    let after: UIImage?
    let kind: ScanKind
    let beforeLabel: String
    let afterLabel: String
    @State private var split: CGFloat = 0.5
    @State private var dragTick = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                pane(after, tone: Theme.petal.opacity(0.4))
                pane(before, tone: Theme.surfaceSoft)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: max(0, w * split))
                    }
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .shadow(color: .black.opacity(0.2), radius: 3)
                    .offset(x: w * split - 1)
                Image(systemName: "arrow.left.and.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .background(Theme.surface, in: .circle)
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                    .offset(x: w * split - 18)
            }
            .overlay(alignment: .topLeading) { tag("Before · \(beforeLabel)") }
            .overlay(alignment: .topTrailing) { tag(after == nil ? afterLabel : "Now · \(afterLabel)") }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let new = min(1, max(0, value.location.x / max(w, 1)))
                        if (new < 0.05) != (split < 0.05) || (new > 0.95) != (split > 0.95) { dragTick += 1 }
                        split = new
                    }
            )
        }
        .frame(height: 280)
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .sensoryFeedback(.impact(weight: .light), trigger: dragTick)
        .accessibilityElement()
        .accessibilityLabel("Before and after comparison")
        .accessibilityValue("\(Int(split * 100)) percent before")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: split = min(1, split + 0.1)
            case .decrement: split = max(0, split - 0.1)
            @unknown default: break
            }
        }
    }

    private func pane(_ image: UIImage?, tone: Color) -> some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .allowsHitTesting(false)
                } else {
                    ZStack {
                        tone
                        LineArt(name: kind == .face ? "face_line" : "body_line", color: Theme.text.opacity(0.3))
                            .padding(40)
                    }
                }
            }
            .clipped()
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: .capsule)
            .padding(10)
    }
}

struct LogWeightSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var saved = 0

    private var value: Double? {
        guard let v = Double(text.replacingOccurrences(of: ",", with: ".")), v > 25, v < 350 else { return nil }
        return v
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Today's weight")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Theme.text)
            NumberField(title: "Weight", unit: "kg", text: $text)
            Button("Save") {
                if let value { store.logWeight(value); saved += 1; dismiss() }
            }
            .buttonStyle(PrimaryButtonStyle(enabled: value != nil))
            .disabled(value == nil)
        }
        .padding(24)
        .presentationBackground(Theme.canvas)
        .sensoryFeedback(.success, trigger: saved)
        .onAppear { if let w = store.currentWeight { text = String(format: "%.1f", w) } }
    }
}
