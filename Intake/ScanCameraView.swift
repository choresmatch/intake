import SwiftUI

struct ScanCameraView: View {
    let kind: ScanKind
    let onClose: () -> Void
    let onResult: (ScanRecord) -> Void

    @Environment(AppStore.self) private var store
    @State private var camera = CameraModel()
    @State private var captured: UIImage?
    @State private var analyzing = false
    @State private var errorText: String?
    @State private var scanPhase = false
    @State private var shutterTick = 0

    private var chips: [String] {
        kind == .face ? ["Acne", "Dryness", "Redness"] : ["Build", "Calories", "Protein"]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geo in
                ZStack {
                    Color.black
                    if let captured {
                        Image(uiImage: captured)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    } else if camera.state == .running {
                        CameraPreview(session: camera.session, device: camera.device)
                    }
                    guide(in: geo.size)
                    if camera.state == .denied { deniedState }
                    if camera.state == .unavailable { unavailableState }
                }
            }
            .clipShape(.rect(cornerRadius: 36, style: .continuous))
            .padding(.horizontal, 12)
            footer
        }
        .background(Theme.canvas.ignoresSafeArea())
        .task { await camera.start(preferFront: kind == .face) }
        .onDisappear { camera.stop() }
        .sensoryFeedback(.impact(weight: .medium), trigger: shutterTick)
        .sensoryFeedback(.error, trigger: errorText) { _, new in new != nil }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .frame(width: 48, height: 48)
                    .background(Theme.surface, in: .rect(cornerRadius: 17, style: .continuous))
            }
            .accessibilityLabel("Close")
            Text(kind.title)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Theme.text)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func guide(in size: CGSize) -> some View {
        let w = min(size.width * 0.68, size.height * 0.5)
        let shape: AnyShape = kind == .face ? AnyShape(Ellipse()) : AnyShape(RoundedRectangle(cornerRadius: w * 0.25))
        let frame = kind == .face ? CGSize(width: w, height: w * 1.38) : CGSize(width: w * 0.9, height: min(size.height * 0.86, w * 2.1))
        ZStack {
            shape
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [2, 9]))
                .frame(width: frame.width, height: frame.height)
            shape
                .trim(from: 0.0, to: 0.18)
                .stroke(Theme.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: frame.width, height: frame.height)
            if analyzing {
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.green.opacity(0.95), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: frame.width + 10, height: 5)
                    .shadow(color: Theme.green, radius: 10)
                    .offset(y: scanPhase ? frame.height / 2 - 20 : -frame.height / 2 + 20)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) { scanPhase = true }
                    }
                    .onDisappear { scanPhase = false }
            }
        }
        .allowsHitTesting(false)
    }

    private var footer: some View {
        VStack(spacing: 14) {
            if let errorText {
                Text("Scan didn't work")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Theme.text)
                Text(errorText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Button("Try again") {
                    withAnimation(Motion.smooth) { self.errorText = nil; captured = nil }
                }
                .buttonStyle(PrimaryButtonStyle())
            } else if analyzing {
                Text("Hold still")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Theme.text)
                Text(kind == .face ? "Analyzing skin…" : "Analyzing body…")
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    ForEach(chips, id: \.self) { chip in
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(Theme.greenDeep)
                            Text(chip).font(.subheadline).foregroundStyle(Theme.text)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Theme.petal, in: .capsule)
                    }
                }
            } else {
                Text(kind == .face ? "Center your face in the oval" : "Step back so your body fits the frame")
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text(kind == .face ? "Bare skin, soft even light works best" : "Fitted clothes, full body in view")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Button(action: shoot) {
                    ZStack {
                        Circle().fill(Theme.surface).frame(width: 82, height: 82)
                        Circle().fill(Theme.green).frame(width: 62, height: 62)
                        Image(systemName: "camera")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Theme.onAccent)
                    }
                    .shadow(color: Theme.text.opacity(0.1), radius: 14, y: 6)
                }
                .buttonStyle(PressableStyle())
                .disabled(camera.state != .running)
                .opacity(camera.state == .running ? 1 : 0.35)
                .accessibilityLabel("Take photo")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .animation(Motion.smooth, value: analyzing)
    }

    private var deniedState: some View {
        VStack(spacing: 14) {
            IconTile(systemName: "camera.badge.ellipsis", size: 60, fill: Theme.petal, tint: Theme.text)
            Text("Camera access is off").font(.title3.weight(.medium)).foregroundStyle(Theme.text)
            Text("Allow camera access in Settings to scan.").foregroundStyle(Theme.muted)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .frame(width: 220)
        }
        .padding(28)
        .background(Theme.surface, in: .rect(cornerRadius: 30, style: .continuous))
        .padding()
    }

    private var unavailableState: some View {
        VStack(spacing: 12) {
            Image(systemName: "video.slash").font(.system(size: 40)).foregroundStyle(Theme.muted)
            Text("No camera found").font(.title3.weight(.medium)).foregroundStyle(Theme.text)
            Text("This device has no camera available right now.").foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(28)
        .background(Theme.surface, in: .rect(cornerRadius: 30, style: .continuous))
        .padding()
    }

    // MARK: Actions

    private func shoot() {
        shutterTick += 1
        Task {
            do {
                let raw = try await camera.capture()
                let jpeg = try AIService.prepareJPEG(raw)
                withAnimation(Motion.smooth) { captured = UIImage(data: jpeg); analyzing = true }
                camera.stop()

                var scan: ScanRecord
                switch kind {
                case .face:
                    scan = try await AIService.analyzeFace(jpeg: jpeg, about: store.profile.aboutSummary, previous: store.latestFace)
                case .body:
                    let p = store.profile
                    scan = try await AIService.analyzeBody(jpeg: jpeg, weightKg: store.currentWeight, heightCm: p.heightCm, goal: p.goal,
                                                           changeKg: p.targetChangeKg, about: p.aboutSummary,
                                                           age: p.age, gender: p.gender, workout: p.workout,
                                                           physique: p.physique, previous: store.latestBody)
                }
                scan.imageFile = store.saveImage(jpeg)
                store.addScan(scan)
                analyzing = false
                onResult(scan)
            } catch {
                print("[Scan] \(kind.rawValue) scan failed: \(error)")
                analyzing = false
                errorText = (error as? LocalizedError)?.errorDescription ?? "Please try again."
                await camera.start(preferFront: kind == .face)
            }
        }
    }
}
