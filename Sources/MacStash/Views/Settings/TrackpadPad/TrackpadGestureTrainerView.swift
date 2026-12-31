import SwiftUI
import MacStashCore
import MacStashDesignSystem

struct TrackpadGestureTrainerView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var coordinator = TrackpadPadCoordinator.shared
    @Binding var selectedProfileID: UUID

    @State private var isTrainerOpen: Bool = false
    @State private var isTestMode: Bool = false
    @State private var newName: String = ""
    @State private var newSymbol: String = "star.fill"
    @State private var newAction: TrackpadPadAction = .toggleDarkMode
    @State private var recordedSamples: [[TrackpadPoint]] = []
    @State private var activeStroke: [TrackpadPoint] = []
    @State private var testMatchText: String? = nil
    @State private var isTrackingLocalDrag: Bool = false
    @State private var ignoreCurrentDragGesture: Bool = false

    private let symbolChoices = [
        "moon.fill", "circle", "checkmark", "bolt.fill", "star.fill",
        "mic.slash.fill", "viewfinder", "lock.fill", "playpause.fill", "command"
    ]

    private var profileIndex: Int? {
        appState.settings.trackpadPadConfig.profiles.firstIndex(where: { $0.id == selectedProfileID })
    }

    var body: some View {
        SettingsCard(
            title: appState.localized("trackpadPad.gestures.title"),
            systemImage: "scribble.variable",
            accentColor: .purple
        ) {
            if let idx = profileIndex {
                let gestures = appState.settings.trackpadPadConfig.profiles[idx].gestures

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isTrainerOpen.toggle()
                            isTestMode = false
                            syncCaptureHook()
                        }
                    } label: {
                        Label(appState.localized("trackpadPad.gestures.teachNew"), systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isTestMode.toggle()
                            if isTestMode { isTrainerOpen = false }
                            activeStroke = []
                            testMatchText = nil
                            syncCaptureHook()
                        }
                    } label: {
                        Label(appState.localized("trackpadPad.gestures.testMode"), systemImage: "waveform.path.ecg")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button(appState.localized("trackpadPad.gestures.restoreDefaults")) {
                        appState.settings.trackpadPadConfig.profiles[idx].gestures = UnistrokeRecognizer.defaultTemplates()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                }

                if isTrainerOpen {
                    trainerPanel(profileIndex: idx)
                        .padding(.top, 6)
                } else if isTestMode {
                    testCanvasPanel(templates: gestures)
                        .padding(.top, 6)
                }

                Divider()

                VStack(spacing: 8) {
                    ForEach(Array(gestures.enumerated()), id: \.element.id) { gIdx, template in
                        gestureRow(profileIndex: idx, gestureIndex: gIdx, template: template)
                    }
                }
            }
        }
        .onDisappear {
            TrackpadPadCoordinator.shared.isCapturingTrainingStroke = false
            TrackpadPadCoordinator.shared.onTrainingStrokeCaptured = nil
            TrackpadPadCoordinator.shared.onTrainingStrokeLiveUpdated = nil
        }
    }

    private func gestureRow(profileIndex: Int, gestureIndex: Int, template: TrackpadGestureTemplate) -> some View {
        HStack(spacing: 10) {
            gestureThumbnail(points: template.samples.first ?? [], color: template.isEnabled ? .purple : .secondary)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

            Image(systemName: template.symbolName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.purple)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(template.name)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(template.action.shortDisplayName())
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { appState.settings.trackpadPadConfig.profiles[profileIndex].gestures[gestureIndex].isEnabled },
                set: { appState.settings.trackpadPadConfig.profiles[profileIndex].gestures[gestureIndex].isEnabled = $0 }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.mini)

            Button(role: .destructive) {
                appState.settings.trackpadPadConfig.profiles[profileIndex].gestures.remove(at: gestureIndex)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private func trainerPanel(profileIndex: Int) -> some View {
        let required = Defaults.TrackpadPad.requiredTrainingSamples
        let consistency = UnistrokeRecognizer.sampleConsistency(samples: recordedSamples)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(appState.localized("trackpadPad.gestures.drawThreePrompt"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(recordedSamples.count)/\(required)")
                    .font(.system(size: 11.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(recordedSamples.count >= required ? .green : .purple)
            }

            drawingPad(ghostSamples: recordedSamples) { completedStroke in
                guard recordedSamples.count < required else { return }
                recordedSamples.append(completedStroke)
            }

            if recordedSamples.count >= 2 {
                HStack(spacing: 6) {
                    Image(systemName: consistency >= 0.72 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(consistency >= 0.72 ? .green : .orange)
                    Text("\(appState.localized("trackpadPad.gestures.consistency")): \(Int((consistency * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }
            }

            HStack(spacing: 8) {
                TextField(appState.localized("trackpadPad.gestures.namePlaceholder"), text: $newName)
                    .textFieldStyle(.roundedBorder)

                Picker("", selection: $newSymbol) {
                    ForEach(symbolChoices, id: \.self) { sym in
                        Image(systemName: sym).tag(sym)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 66)
            }

            TrackpadPadActionPicker(
                label: appState.localized("trackpadPad.gestures.actionLabel"),
                action: $newAction,
                localize: appState.localized
            )

            HStack(spacing: 8) {
                Button(appState.localized("trackpadPad.gestures.clearSamples")) {
                    recordedSamples.removeAll()
                    activeStroke.removeAll()
                }
                .controlSize(.small)

                Spacer()

                Button(appState.localized("trackpadPad.gestures.save")) {
                    let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let template = TrackpadGestureTemplate(
                        name: trimmed.isEmpty ? "Custom Shape" : trimmed,
                        symbolName: newSymbol,
                        action: newAction,
                        samples: recordedSamples,
                        isEnabled: true,
                        isBuiltIn: false
                    )
                    appState.settings.trackpadPadConfig.profiles[profileIndex].gestures.append(template)
                    recordedSamples.removeAll()
                    activeStroke.removeAll()
                    newName = ""
                    isTrainerOpen = false
                    syncCaptureHook()
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .disabled(recordedSamples.count < required)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.purple.opacity(0.06))
        )
    }

    private func testCanvasPanel(templates: [TrackpadGestureTemplate]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(appState.localized("trackpadPad.gestures.testPrompt"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let text = testMatchText {
                    Text(text)
                        .font(.system(size: 11.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(.cyan)
                }
            }

            drawingPad(ghostSamples: []) { completedStroke in
                let minConf = appState.settings.trackpadPadConfig.gestureMinConfidence
                if let match = UnistrokeRecognizer.recognize(
                    stroke: completedStroke,
                    templates: templates,
                    minConfidence: minConf
                ) {
                    let pct = Int((match.confidence * 100.0).rounded())
                    testMatchText = "\(match.template.name) (\(pct)%)"
                } else {
                    testMatchText = appState.localized("trackpadPad.gestures.noMatch")
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.cyan.opacity(0.06))
        )
    }

    private func drawingPad(ghostSamples: [[TrackpadPoint]], onCommit: @escaping ([TrackpadPoint]) -> Void) -> some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.24))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    )

                Canvas { context, canvasSize in
                    for sample in ghostSamples {
                        strokePath(points: sample, in: canvasSize, context: &context, color: .purple.opacity(0.35), width: 3)
                    }
                    strokePath(points: activeStroke, in: canvasSize, context: &context, color: .white, width: 4.5)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        if !isTrackingLocalDrag {
                            isTrackingLocalDrag = true
                            // Latch whether this drag started while raw trackpad trigger capture was held.
                            // Prevents tail-end contamination if the user releases Command before lifting their finger.
                            ignoreCurrentDragGesture = coordinator.isTriggerHeld
                        }
                        guard !ignoreCurrentDragGesture && !coordinator.isTriggerHeld else { return }
                        let nx = max(0.0, min(1.0, value.location.x / max(1, size.width)))
                        let ny = max(0.0, min(1.0, 1.0 - (value.location.y / max(1, size.height))))
                        activeStroke.append(TrackpadPoint(x: nx, y: ny))
                    }
                    .onEnded { _ in
                        let shouldIgnore = ignoreCurrentDragGesture || coordinator.isTriggerHeld
                        isTrackingLocalDrag = false
                        ignoreCurrentDragGesture = false
                        guard !shouldIgnore else { return }
                        let finished = activeStroke
                        activeStroke.removeAll()
                        if UnistrokeRecognizer.isValidStroke(finished) {
                            onCommit(finished)
                        }
                    }
            )
        }
        .frame(height: 150)
    }

    private func gestureThumbnail(points: [TrackpadPoint], color: Color) -> some View {
        Canvas { context, size in
            guard points.count >= 2 else { return }
            let scaled = UnistrokeRecognizer.scaleToSquare(points, size: Double(min(size.width, size.height) * 0.72))
            let centered = UnistrokeRecognizer.translateToOrigin(scaled)
            var path = Path()
            for (idx, p) in centered.enumerated() {
                let pt = CGPoint(x: size.width * 0.5 + p.x, y: size.height * 0.5 - p.y)
                if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }

    private func strokePath(
        points: [TrackpadPoint],
        in size: CGSize,
        context: inout GraphicsContext,
        color: Color,
        width: CGFloat
    ) {
        guard points.count >= 2 else { return }
        var path = Path()
        for (idx, pt) in points.enumerated() {
            let p = CGPoint(x: pt.x * size.width, y: (1.0 - pt.y) * size.height)
            if idx == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func syncCaptureHook() {
        let shouldCapture = isTrainerOpen || isTestMode
        TrackpadPadCoordinator.shared.isCapturingTrainingStroke = shouldCapture
        if shouldCapture {
            TrackpadPadCoordinator.shared.onTrainingStrokeLiveUpdated = { pts in
                activeStroke = pts
            }
            TrackpadPadCoordinator.shared.onTrainingStrokeCaptured = { pts in
                activeStroke.removeAll()
                if isTrainerOpen && recordedSamples.count < Defaults.TrackpadPad.requiredTrainingSamples {
                    recordedSamples.append(pts)
                } else if isTestMode, let idx = profileIndex {
                    let templates = appState.settings.trackpadPadConfig.profiles[idx].gestures
                    let minConf = appState.settings.trackpadPadConfig.gestureMinConfidence
                    if let match = UnistrokeRecognizer.recognize(stroke: pts, templates: templates, minConfidence: minConf) {
                        let pct = Int((match.confidence * 100.0).rounded())
                        testMatchText = "\(match.template.name) (\(pct)%)"
                    } else {
                        testMatchText = appState.localized("trackpadPad.gestures.noMatch")
                    }
                }
            }
        } else {
            TrackpadPadCoordinator.shared.onTrainingStrokeLiveUpdated = nil
            TrackpadPadCoordinator.shared.onTrainingStrokeCaptured = nil
        }
    }
}
