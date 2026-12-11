import SwiftUI

/// The tape measure: point the dot, tap +, read the result.
struct MeasureScreen: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore
    @StateObject private var engine = ARMeasureEngine()
    @State private var showSave = false
    @State private var saveTitle = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            if engine.isSupported {
                ARViewContainer(engine: engine)
                    .ignoresSafeArea()
                MeasureOverlay(engine: engine)
                    .ignoresSafeArea()
                controls
            } else {
                UnsupportedARView()
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
        .onAppear {
            engine.formatLength = settings.length
            engine.formatArea = settings.area
            engine.start()
        }
        .onDisappear {
            engine.pause()
        }
        .alert("Save measurement", isPresented: $showSave) {
            TextField("Name, such as Bedroom window", text: $saveTitle)
            Button("Save") { save() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It's saved with a photo, under Saved.")
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Picker("Mode", selection: $engine.mode) {
                ForEach(MeasureMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                QualityBadge(quality: engine.quality)
                Spacer()
                if engine.hasLiDAR {
                    Label("LiDAR", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }

            Text(engine.guidance)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            ReadingCard(reading: engine.currentReading)

            HStack(spacing: 22) {
                CircleButton(symbol: "arrow.uturn.backward", label: "Undo") {
                    engine.undo()
                }
                .disabled(!engine.canUndo)

                CircleButton(symbol: "trash", label: "Clear all") {
                    engine.clearAll()
                }
                .disabled(!engine.canUndo)

                AddPointButton {
                    if engine.addPoint() { settings.tap() } else { settings.warn() }
                }

                if engine.mode == .area, engine.inProgress.count >= 3 {
                    CircleButton(symbol: "checkmark", label: "Close shape") {
                        engine.closeArea()
                        settings.success()
                    }
                } else {
                    CircleButton(symbol: "square.and.arrow.down", label: "Save") {
                        saveTitle = engine.completed.last?.kind.title ?? ""
                        showSave = true
                    }
                    .disabled(engine.completed.isEmpty)
                }
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func save() {
        guard let last = engine.completed.last else { return }
        let trimmed = saveTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? last.kind.title : trimmed
        let store = self.store
        let settings = self.settings
        engine.snapshot { image in
            let photo = image.flatMap { store.savePhoto($0) }
            store.add(last.record(title: title, photoFile: photo))
            settings.success()
            showToast("Saved")
        }
    }

    private func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toast == text { toast = nil }
        }
    }
}

/// Labels for finished measurements and the crosshair, drawn over the camera.
struct MeasureOverlay: View {
    @ObservedObject var engine: ARMeasureEngine

    var body: some View {
        ZStack {
            ForEach(engine.labels) { label in
                Text(label.text)
                    .font(.footnote.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.7), in: Capsule())
                    .position(label.position)
            }
            Reticle(quality: engine.quality, snapping: engine.snapsToStart)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

struct Reticle: View {
    let quality: ReadingQuality
    let snapping: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(quality.color, lineWidth: 2.5)
                .frame(width: snapping ? 36 : 26, height: snapping ? 36 : 26)
            Circle()
                .fill(quality.color)
                .frame(width: 6, height: 6)
        }
        .shadow(color: .black.opacity(0.6), radius: 2)
        .animation(.easeOut(duration: 0.15), value: snapping)
        .accessibilityHidden(true)
    }
}

struct QualityBadge: View {
    let quality: ReadingQuality

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(quality.color)
                .frame(width: 9, height: 9)
            Text(quality.title)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reading: \(quality.title)")
    }
}

/// The reading in big numbers with the extra details underneath.
struct ReadingCard: View {
    @EnvironmentObject private var settings: AppSettings
    let reading: CurrentReading?

    init(reading: CurrentReading?) {
        self.reading = reading
    }

    var body: some View {
        if let reading {
            VStack(spacing: 10) {
                if reading.isArea {
                    ReadingView(value: settings.area(reading.value),
                                other: LengthFormat.area(reading.value, system: settings.unitSystem.other),
                                caption: reading.caption)
                } else {
                    ReadingView(value: settings.length(reading.value), other: settings.otherLength(reading.value),
                                caption: reading.caption)
                }
                if let segment = reading.segment {
                    HStack(spacing: 6) {
                        DetailChip(title: "Across", value: settings.length(segment.horizontal))
                        DetailChip(title: "Up/down", value: settings.length(abs(segment.vertical)))
                        DetailChip(title: "Angle", value: String(format: "%.0f°", segment.angleFromLevel))
                        if let above = reading.aboveFloor {
                            DetailChip(title: "Above floor", value: settings.length(above))
                        }
                    }
                    if segment.isLevel {
                        Label("Level", systemImage: "level").font(.caption.weight(.semibold)).foregroundStyle(.green)
                    } else if segment.isPlumb {
                        Label("Straight up and down", systemImage: "arrow.up.and.down").font(.caption.weight(.semibold)).foregroundStyle(.green)
                    }
                }
                if let perimeter = reading.perimeter {
                    DetailChip(title: "Around the edge", value: settings.length(perimeter))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 50, height: 50)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct AddPointButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 74, height: 74)
                .background(Circle().fill(Color.white))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add point")
    }
}

struct UnsupportedARView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Camera measuring isn't available", systemImage: "camera.metering.unknown")
        } description: {
            Text("Measuring needs a real iPhone camera. It doesn't work in the simulator or on devices without ARKit.")
        }
    }
}

/// A focused camera view that measures one thing and hands the result back, used by the window helper.
struct ARMeasureSheet: View {
    let title: String
    let instruction: String
    let mode: MeasureMode
    let onUse: (Double) -> Void

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @StateObject private var engine = ARMeasureEngine()

    init(title: String, instruction: String, mode: MeasureMode, onUse: @escaping (Double) -> Void) {
        self.title = title
        self.instruction = instruction
        self.mode = mode
        self.onUse = onUse
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if engine.isSupported {
                    ARViewContainer(engine: engine)
                        .ignoresSafeArea()
                    MeasureOverlay(engine: engine)
                        .ignoresSafeArea()
                    VStack(spacing: 12) {
                        Text(instruction)
                            .font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.center)
                            .padding(12)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        HStack {
                            QualityBadge(quality: engine.quality)
                            Spacer()
                        }
                        Text(engine.guidance)
                            .font(.footnote)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                        Spacer()
                        ReadingCard(reading: engine.currentReading)
                        HStack(spacing: 28) {
                            CircleButton(symbol: "arrow.uturn.backward", label: "Undo") { engine.undo() }
                                .disabled(!engine.canUndo)
                            AddPointButton {
                                if engine.addPoint() { settings.tap() } else { settings.warn() }
                            }
                            Button {
                                if let value = engine.lastValue {
                                    settings.success()
                                    onUse(value)
                                    dismiss()
                                }
                            } label: {
                                Text("Use")
                                    .font(.headline)
                                    .frame(width: 64, height: 50)
                                    .background(engine.lastValue == nil ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Theme.accent),
                                                in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(engine.lastValue == nil)
                        }
                    }
                    .padding()
                } else {
                    UnsupportedARView()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear {
            engine.mode = mode
            engine.formatLength = settings.length
            engine.formatArea = settings.area
            engine.start()
        }
        .onDisappear {
            engine.pause()
        }
    }
}
