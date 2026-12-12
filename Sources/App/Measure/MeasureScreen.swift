import SwiftUI
import UIKit

/// A photo ready to share.
struct SharedPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// The tape measure: point the dot, tap +, read the result.
struct MeasureScreen: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore
    @StateObject private var engine = ARMeasureEngine()
    @State private var showSave = false
    @State private var saveTitle = ""
    @State private var toast: String?
    @State private var sharedPhoto: SharedPhoto?
    @State private var choosingFitSize = false

    var body: some View {
        ZStack {
            if engine.isSupported {
                ARViewContainer(engine: engine)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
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
            configureEngine()
            engine.start()
        }
        .onDisappear {
            engine.pause()
        }
        .onChange(of: settings.snapToEdges) { _, on in engine.snapEnabled = on }
        .onChange(of: settings.showMagnifier) { _, on in engine.loupeEnabled = on }
        .alert("Save measurement", isPresented: $showSave) {
            TextField("Name, such as Bedroom window", text: $saveTitle)
            Button("Save") { save() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It's saved in your Library with a photo that shows the sizes.")
        }
        .sheet(item: $sharedPhoto) { photo in
            PhotoShareSheet(photo: photo)
        }
        .sheet(isPresented: $choosingFitSize) {
            FitSizeSheet(current: engine.fitSize) { name, size in
                engine.setFitBox(name: name, size: size)
            }
        }
    }

    private func configureEngine() {
        engine.formatLength = settings.length
        engine.formatArea = settings.area
        engine.speakLength = settings.spokenLength
        engine.speakArea = settings.spokenArea
        engine.snapEnabled = settings.snapToEdges
        engine.loupeEnabled = settings.showMagnifier
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Picker("Mode", selection: $engine.mode) {
                ForEach(MeasureMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

            HStack(spacing: 8) {
                QualityBadge(quality: engine.quality)
                if engine.hasLiDAR {
                    Label("LiDAR", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .accessibilityLabel("LiDAR sensor in use")
                }
                Spacer()
                if engine.mode.canRepeat {
                    Toggle(isOn: $engine.repeatEnabled) {
                        Text("×3")
                            .font(.subheadline.weight(.bold))
                    }
                    .toggleStyle(.button)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Measure three times and average")
                }
                if engine.mode != .fit {
                    Toggle(isOn: $settings.showMagnifier) {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .toggleStyle(.button)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Magnifier")
                }
                Button {
                    sharePhoto()
                } label: {
                    Image(systemName: "photo.badge.arrow.down")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Share a photo with the sizes")
                if engine.hasLiDAR, engine.mode != .fit {
                    Button {
                        takeDepthPhoto()
                    } label: {
                        Image(systemName: "camera.aperture")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Take a 3D photo to measure later")
                }
            }
            .tint(.white)

            if !engine.guidance.isEmpty {
                Text(engine.guidance)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            HStack {
                Spacer()
                if engine.loupeEnabled, engine.mode != .fit, let image = engine.loupeImage {
                    LoupeView(image: image, snapKind: engine.snapKind)
                }
            }

            Spacer()

            if engine.mode == .fit {
                FitPanel(name: engine.fitName, size: engine.fitSize) {
                    choosingFitSize = true
                }
                fitButtons
            } else {
                ReadingCard(reading: engine.currentReading)
                measureButtons
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var measureButtons: some View {
        HStack(spacing: 22) {
            CircleButton(symbol: "arrow.uturn.backward", label: String(localized: "Undo")) {
                engine.undo()
            }
            .disabled(!engine.canUndo)

            CircleButton(symbol: "trash", label: String(localized: "Clear all")) {
                engine.clearAll()
            }
            .disabled(!engine.canUndo)

            AddPointButton(title: nil, label: String(localized: "Add point"),
                           hint: String(localized: "Places a point where the dot is.")) {
                if engine.addPoint() { settings.tap() } else { settings.warn() }
            }

            if engine.mode == .area, engine.inProgress.count >= 3 {
                CircleButton(symbol: "checkmark", label: String(localized: "Close shape")) {
                    engine.closeArea()
                    settings.success()
                }
            } else {
                CircleButton(symbol: "square.and.arrow.down", label: String(localized: "Save")) {
                    saveTitle = engine.completed.last?.kind.localizedTitle ?? ""
                    showSave = true
                }
                .disabled(engine.completed.isEmpty)
            }
        }
        .padding(.bottom, 4)
    }

    /// Saves the camera picture with its LiDAR depth, so sizes can be measured on it later in Library.
    private func takeDepthPhoto() {
        guard let capture = engine.captureDepthPhoto() else {
            settings.warn()
            showToast(String(localized: "No depth yet. Move your iPhone slowly and try again."))
            return
        }
        if store.addDepthPhoto(image: capture.image, map: capture.map, camera: capture.camera,
                               title: String(localized: "3D photo")) {
            settings.success()
            showToast(String(localized: "3D photo saved. Measure on it any time in Library."))
        }
    }

    private var fitButtons: some View {
        HStack(spacing: 8) {
            CircleButton(symbol: "slider.horizontal.3", label: String(localized: "Change size")) {
                choosingFitSize = true
            }
            CircleButton(symbol: "rotate.left", label: String(localized: "Turn left")) {
                engine.rotateFit(by: 15)
                settings.tap()
            }
            AddPointButton(title: engine.fitPlaced ? String(localized: "Move") : String(localized: "Place"),
                           label: engine.fitPlaced ? String(localized: "Move the box") : String(localized: "Place the box"),
                           hint: String(localized: "Puts the box where the dot is, or picks it up again.")) {
                if engine.addPoint() { settings.tap() } else { settings.warn() }
            }
            CircleButton(symbol: "rotate.right", label: String(localized: "Turn right")) {
                engine.rotateFit(by: -15)
                settings.tap()
            }
            CircleButton(symbol: "trash", label: String(localized: "Remove the box")) {
                engine.clearAll()
            }
        }
        .padding(.bottom, 4)
    }

    private func save() {
        let trimmed = saveTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? (engine.completed.last?.kind.localizedTitle ?? String(localized: "Measurement")) : trimmed
        let store = self.store
        let settings = self.settings
        let engine = self.engine
        engine.annotatedSnapshot { image in
            let photo = image.flatMap { store.savePhoto($0) }
            guard let record = engine.lastRecord(title: title, photoFile: photo) else { return }
            if store.add(record) {
                settings.success()
                showToast(photo == nil
                    ? String(localized: "Measurement saved without a photo")
                    : String(localized: "Measurement saved"))
            }
        }
    }

    private func sharePhoto() {
        engine.annotatedSnapshot { image in
            guard let image else { return }
            sharedPhoto = SharedPhoto(image: image)
        }
    }

    private func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toast == text { toast = nil }
        }
    }
}

/// Labels, the crosshair and the snap marker, drawn over the camera. Hidden from VoiceOver, which
/// reads the reading card instead.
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
            if let point = engine.snapScreenPoint, engine.snapKind != .none {
                SnapMarker(kind: engine.snapKind)
                    .position(point)
            }
            Reticle(quality: engine.quality, snapping: engine.snapsToStart || engine.snapKind == .corner)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
    }
}

/// Shows where the crosshair snapped: a diamond on an edge, a square on a corner.
struct SnapMarker: View {
    let kind: SnapKind

    var body: some View {
        Group {
            if kind == .corner {
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.white, lineWidth: 2.5)
                    .frame(width: 14, height: 14)
            } else {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.white)
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(45))
            }
        }
        .shadow(color: .black.opacity(0.7), radius: 2)
    }
}

/// A zoomed-in circle of the camera image around the crosshair.
struct LoupeView: View {
    let image: UIImage
    let snapKind: SnapKind

    var body: some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 112, height: 112)
                .clipShape(Circle())
            Path { path in
                path.move(to: CGPoint(x: 56, y: 40))
                path.addLine(to: CGPoint(x: 56, y: 72))
                path.move(to: CGPoint(x: 40, y: 56))
                path.addLine(to: CGPoint(x: 72, y: 56))
            }
            .stroke(snapKind == .none ? Color.white : Color.green, lineWidth: 1.5)
            .frame(width: 112, height: 112)
            .shadow(color: .black.opacity(0.6), radius: 1)
            Circle()
                .stroke(Color.white, lineWidth: 3)
                .frame(width: 112, height: 112)
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Reading: \(quality.title)"))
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
                                other: settings.otherArea(reading.value),
                                caption: reading.caption)
                } else {
                    ReadingView(value: settings.length(reading.value), other: settings.otherLength(reading.value),
                                caption: reading.caption)
                }
                if let plusMinus = reading.plusMinus {
                    Text("Repeat variation: ± \(settings.length(plusMinus)) (not accuracy)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(plusMinus <= 0.005 ? Color.green : Color.orange)
                }
                if let segment = reading.segment {
                    HStack(spacing: 6) {
                        DetailChip(title: String(localized: "Across"), value: settings.length(segment.horizontal))
                        DetailChip(title: String(localized: "Up/down"), value: settings.length(abs(segment.vertical)))
                        DetailChip(title: String(localized: "Angle"), value: segment.angleFromLevel.decimal(0) + "°")
                        if let above = reading.aboveFloor {
                            DetailChip(title: String(localized: "Above floor"), value: settings.length(above))
                        }
                    }
                    if segment.isLevel {
                        Label("Level", systemImage: "level").font(.caption.weight(.semibold)).foregroundStyle(.green)
                    } else if segment.isPlumb {
                        Label("Straight up and down", systemImage: "arrow.up.and.down").font(.caption.weight(.semibold)).foregroundStyle(.green)
                    }
                }
                if let perimeter = reading.perimeter {
                    DetailChip(title: String(localized: "Around the edge"), value: settings.length(perimeter))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenSummary(reading))
        }
    }

    private func spokenSummary(_ reading: CurrentReading) -> String {
        let value = reading.isArea ? settings.spokenArea(reading.value) : settings.spokenLength(reading.value)
        var text = "\(reading.caption): \(value)"
        if let plusMinus = reading.plusMinus {
            text += ", " + String(localized: "plus or minus \(settings.spokenLength(plusMinus))")
        }
        if let segment = reading.segment {
            if segment.isLevel {
                text += ", " + String(localized: "level")
            } else if segment.isPlumb {
                text += ", " + String(localized: "straight up and down")
            }
        }
        return text
    }
}

/// The "Will it fit?" box: its name and size, with a button to change it.
struct FitPanel: View {
    @EnvironmentObject private var settings: AppSettings
    let name: String
    let size: Vec3
    let onChange: () -> Void

    init(name: String, size: Vec3, onChange: @escaping () -> Void) {
        self.name = name
        self.size = size
        self.onChange = onChange
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.title2)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                Text("\(settings.length(size.x)) wide · \(settings.length(size.z)) deep · \(settings.length(size.y)) high")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text("Visual guide only. Does not detect collisions or clearance.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Change", action: onChange)
                .buttonStyle(.bordered)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Pick a furniture size or type your own for "Will it fit?".
struct FitSizeSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    let onChoose: (String, Vec3) -> Void
    @State private var width: Double?
    @State private var depth: Double?
    @State private var height: Double?
    @State private var pasted = ""

    init(current: Vec3, onChoose: @escaping (String, Vec3) -> Void) {
        self.onChoose = onChoose
        _width = State(initialValue: current.x)
        _depth = State(initialValue: current.z)
        _height = State(initialValue: current.y)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste a size, such as 84\"W x 36\"D x 34\"H", text: $pasted, axis: .vertical)
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.first ?? ""
                        DispatchQueue.main.async { pasted = text }
                    }
                    if let product = ProductSize.parse(pasted) {
                        Button {
                            onChoose(String(localized: "Pasted size"), Vec3(product.width, product.height, product.depth))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show it life-size")
                                    .font(.headline)
                                Text(product.isFlat
                                     ? String(localized: "\(settings.length(product.width)) × \(settings.length(product.depth)), flat")
                                     : String(localized: "\(settings.length(product.width)) wide · \(settings.length(product.depth)) deep · \(settings.length(product.height)) high"))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Label("No size found. Try the dimensions line, such as 84 x 36 x 34 in.",
                              systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text("From a store listing")
                } footer: {
                    Text("Copy the size from any store's page. Inches are assumed when no unit is given.")
                }
                Section("Your own size") {
                    LengthInputRow(title: String(localized: "Width"), hint: String(localized: "Side to side."), value: $width)
                    LengthInputRow(title: String(localized: "Depth"), hint: String(localized: "Front to back."), value: $depth)
                    LengthInputRow(title: String(localized: "Height"), hint: String(localized: "Floor to top."), value: $height)
                    Button("Use this size") {
                        if let width, let depth, let height {
                            onChoose(String(localized: "Your size"), Vec3(width, height, depth))
                            dismiss()
                        }
                    }
                    .disabled(!isValid)
                }
                Section("Common sizes") {
                    ForEach(FitPreset.all) { preset in
                        Button {
                            onChoose(preset.name, preset.size)
                            dismiss()
                        } label: {
                            HStack {
                                Text(preset.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(settings.length(preset.size.x)) × \(settings.length(preset.size.z))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Box size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var isValid: Bool {
        guard let width, let depth, let height else { return false }
        return width > 0.05 && depth > 0.05 && height > 0.02 && width < 20 && depth < 20 && height < 10
    }
}

/// A photo with the sizes drawn on, ready to share or save.
struct PhotoShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    let photo: SharedPhoto

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("Photo of the measurements")
                ShareLink(item: Image(uiImage: photo.image),
                          preview: SharePreview(String(localized: "Measurements"), image: Image(uiImage: photo.image))) {
                    Label("Share or save the photo", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding()
            .navigationTitle("Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(width: 50)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The big round button: + for points, or a word such as Place or Move.
struct AddPointButton: View {
    let title: String?
    let label: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let title {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 32, weight: .bold))
                }
            }
            .foregroundStyle(.black)
            .frame(width: 74, height: 74)
            .background(Circle().fill(Theme.accent))
            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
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
                        .accessibilityHidden(true)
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
                            Toggle(isOn: $engine.repeatEnabled) {
                                Text("×3")
                                    .font(.subheadline.weight(.bold))
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.bordered)
                            .tint(.white)
                            .accessibilityLabel("Measure three times and average")
                            Spacer()
                            if engine.loupeEnabled, let image = engine.loupeImage {
                                LoupeView(image: image, snapKind: engine.snapKind)
                            }
                        }
                        if !engine.guidance.isEmpty {
                            Text(engine.guidance)
                                .font(.footnote)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        Spacer()
                        ReadingCard(reading: engine.currentReading)
                        HStack(spacing: 28) {
                            CircleButton(symbol: "arrow.uturn.backward", label: String(localized: "Undo")) { engine.undo() }
                                .disabled(!engine.canUndo)
                            AddPointButton(title: nil, label: String(localized: "Add point"),
                                           hint: String(localized: "Places a point where the dot is.")) {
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
                            .accessibilityHint("Uses this measurement in the window helper.")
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
            engine.speakLength = settings.spokenLength
            engine.speakArea = settings.spokenArea
            engine.snapEnabled = settings.snapToEdges
            engine.loupeEnabled = settings.showMagnifier
            engine.start()
        }
        .onDisappear {
            engine.pause()
        }
    }
}
