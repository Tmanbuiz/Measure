import SwiftUI
import UIKit

/// What the camera is measuring for the window helper.
enum WindowTarget: String, Identifiable {
    case width
    case top
    case sill
    case ceiling
    case heater

    var id: String { rawValue }

    var title: String {
        switch self {
        case .width: return String(localized: "Frame width")
        case .top: return String(localized: "Top of frame")
        case .sill: return String(localized: "Sill height")
        case .ceiling: return String(localized: "Ceiling height")
        case .heater: return String(localized: "Top of heater")
        }
    }

    var instruction: String {
        switch self {
        case .width:
            return String(localized: "Aim at the outside edge of the frame on one side and tap +. Then aim at the outside edge on the other side and tap + again.")
        case .top:
            return String(localized: "Show the floor to the camera for a moment. Then aim at the top edge of the frame and tap +.")
        case .sill:
            return String(localized: "Show the floor to the camera for a moment. Then aim at the bottom edge of the frame and tap +.")
        case .ceiling:
            return String(localized: "Show the floor to the camera for a moment. Then aim at the ceiling above the window and tap +.")
        case .heater:
            return String(localized: "Show the floor to the camera for a moment. Then aim at the top of the heater and tap +.")
        }
    }

    var mode: MeasureMode { self == .width ? .distance : .height }
}

/// The Windows tab.
struct WindowHelperScreen: View {
    var body: some View {
        NavigationStack {
            WindowHelperForm()
        }
    }
}

/// Measure a window, then see which curtains, rod and blinds fit. Can start from a window found in a room scan.
struct WindowHelperForm: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore

    @State private var frameWidth: Double?
    @State private var frameTop: Double?
    @State private var sill: Double?
    @State private var ceiling: Double?
    @State private var hasHeater = false
    @State private var heaterTop: Double? = 0.25
    @State private var preferences = CurtainPreferences()
    @State private var target: WindowTarget?
    @State private var showSave = false
    @State private var windowName = ""
    @State private var savedMessage = false
    @State private var step = 0
    @State private var scannedNote: String?
    private let editingWindow: SavedWindow?

    init(initial: WindowMeasurements? = nil, sourceName: String? = nil, savedWindow: SavedWindow? = nil) {
        editingWindow = savedWindow
        let original = savedWindow?.measurements ?? initial
        _frameWidth = State(initialValue: original?.frameWidth)
        _frameTop = State(initialValue: original?.frameTopHeight)
        _sill = State(initialValue: original?.sillHeight)
        _ceiling = State(initialValue: original?.ceilingHeight)
        _hasHeater = State(initialValue: original?.heaterTopHeight != nil)
        _heaterTop = State(initialValue: original?.heaterTopHeight ?? 0.25)
        _preferences = State(initialValue: savedWindow?.preferences ?? CurtainPreferences())
        _windowName = State(initialValue: savedWindow?.name ?? "")
        _step = State(initialValue: savedWindow == nil ? 0 : 2)
        _scannedNote = State(initialValue: sourceName)
    }

    private var measurements: WindowMeasurements? {
        guard validationMessage == nil, let width = frameWidth, let top = frameTop else { return nil }
        return WindowMeasurements(frameWidth: width, frameTopHeight: top, sillHeight: sill, ceilingHeight: ceiling,
                                  heaterTopHeight: hasHeater ? heaterTop : nil)
    }

    private var validationMessage: String? {
        guard let width = frameWidth, let top = frameTop else {
            return String(localized: "Add the frame width and height to the top of the window.")
        }
        if width < 0.1 || width > 12 { return String(localized: "Please check the frame width (10 cm to 12 m).") }
        if top < 0.3 || top > 8 { return String(localized: "Please check the height to the top of the frame.") }
        if let sill, (sill < 0 || sill >= top) { return String(localized: "The sill must be below the top of the frame.") }
        if let ceiling, (ceiling <= top || ceiling > 12) { return String(localized: "The ceiling must be higher than the frame.") }
        if hasHeater {
            guard let heaterTop, heaterTop >= 0, heaterTop < top else {
                return String(localized: "Please check the heater's height beneath the window.")
            }
        }
        return nil
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Step \(step + 1) of 3").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { index in
                            Capsule().fill(index <= step ? Theme.accent : Color.secondary.opacity(0.20))
                                .frame(height: 5)
                        }
                    }
                    Text(step == 0 ? "Measure your window" : (step == 1 ? "Choose your style" : "Your fitting plan"))
                        .font(.headline)
                }
                .padding(.vertical, 6)
            }
            if step == 0 {
            Section {
                WindowMeasurementGuide()
            }
            if let scannedNote {
                Section {
                    Label {
                        Text("Sizes from the room scan of \(scannedNote). Scans are close but not exact, so check the width with the camera or a tape before you buy.")
                    } icon: {
                        Image(systemName: "viewfinder")
                            .foregroundStyle(Theme.accent)
                    }
                    .font(.callout)
                }
            }
            if !scannedWindows.isEmpty {
                Section {
                    Menu {
                        ForEach(scannedWindows) { item in
                            Button(item.title) { use(item) }
                        }
                    } label: {
                        Label("Use a window from a room scan", systemImage: "square.split.bottomrightquarter")
                    }
                }
            }
            Section {
                LengthInputRow(title: WindowTarget.width.title, hint: String(localized: "Outside edge to outside edge of the frame or trim."), value: $frameWidth) {
                    target = .width
                }
                LengthInputRow(title: WindowTarget.top.title, hint: String(localized: "From the floor to the top of the frame."), value: $frameTop) {
                    target = .top
                }
                LengthInputRow(title: WindowTarget.sill.title, hint: String(localized: "From the floor to the bottom of the frame. Needed for sill-length curtains."), value: $sill) {
                    target = .sill
                }
                LengthInputRow(title: WindowTarget.ceiling.title, hint: String(localized: "Optional. Keeps the rod below the ceiling."), value: $ceiling) {
                    target = .ceiling
                }
                Toggle("Electric baseboard heater under the window", isOn: $hasHeater)
                if hasHeater {
                    LengthInputRow(title: WindowTarget.heater.title, hint: String(localized: "From the floor to the top of the heater."), value: $heaterTop) {
                        target = .heater
                    }
                }
            } header: {
                Text("Your window")
            } footer: {
                Text("Tap the camera button to measure with your iPhone, or type the number.")
            }
            if let validationMessage {
                Section {
                    Label(validationMessage, systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            }
            if step == 1 {
            Section("Curtains") {
                Picker("Style", selection: $preferences.style) {
                    ForEach(CurtainStyle.allCases) { style in
                        Text(style.localizedTitle).tag(style)
                    }
                }
                Picker("Hangs by", selection: $preferences.heading) {
                    ForEach(CurtainHeading.allCases) { heading in
                        Text(heading.localizedTitle).tag(heading)
                    }
                }
                Picker("Fullness", selection: $preferences.fullness) {
                    Text("Flatter, 1.5×").tag(1.5)
                    Text("Standard, 2×").tag(2.0)
                    Text("Extra full, 2.5×").tag(2.5)
                }
                Stepper(value: $preferences.rodGapAboveFrame, in: 0...0.5, step: 0.01) {
                    LabeledContent("Rod above frame", value: settings.length(preferences.rodGapAboveFrame))
                }
                Stepper(value: $preferences.rodExtensionPerSide, in: 0.05...0.5, step: 0.01) {
                    LabeledContent("Rod past each side", value: settings.length(preferences.rodExtensionPerSide))
                }
            }
            }
            if step == 2 {
            if let measurements {
                CurtainResultsSections(measurements: measurements, preferences: preferences)
                Section {
                    NavigationLink {
                        ListingCheckView(measurements: measurements, preferences: preferences)
                    } label: {
                        Label("Check a product listing", systemImage: "tag")
                    }
                    Button {
                        if editingWindow == nil { windowName = "" }
                        showSave = true
                    } label: {
                        Label(editingWindow == nil ? "Save this window" : "Update this window",
                              systemImage: "square.and.arrow.down")
                    }
                }
            } else {
                Section {
                    Text("Return to the measurements and check the window sizes before continuing.")
                        .foregroundStyle(.secondary)
                }
            }
            }
            Section {
                HStack {
                    if step > 0 {
                        Button("Back") { withAnimation { step -= 1 } }
                            .buttonStyle(.bordered)
                    }
                    Spacer()
                    if step < 2 {
                        Button("Continue") { withAnimation { step += 1 } }
                            .buttonStyle(.borderedProminent)
                            .disabled(step == 0 && measurements == nil)
                    } else {
                        Button("Edit measurements") { withAnimation { step = 0 } }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .navigationTitle("Window planner")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .sheet(item: $target) { item in
            ARMeasureSheet(title: item.title, instruction: item.instruction, mode: item.mode) { value in
                assign(value, to: item)
            }
        }
        .alert("Save window", isPresented: $showSave) {
            TextField("Name, such as Bedroom", text: $windowName)
            Button("Save") { saveWindow() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Window saved", isPresented: $savedMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("You'll find it in your Library.")
        }
    }

    /// Windows from saved room scans that know how high they sit above the floor.
    private var scannedWindows: [ScannedWindow] {
        store.rooms.flatMap { room in
            room.plan.windows.enumerated().compactMap { item -> ScannedWindow? in
                let index = item.offset
                let window = item.element
                guard let bottom = window.bottom else { return nil }
                let size = "\(settings.length(window.length)) × \(settings.length(window.height))"
                return ScannedWindow(id: window.id, roomName: room.name,
                                     title: String(localized: "\(room.name), window \(String(index + 1)) (\(size))"),
                                     measurements: WindowMeasurements(frameWidth: window.length, frameTopHeight: bottom + window.height,
                                                                      sillHeight: bottom, ceilingHeight: room.plan.ceilingHeight))
            }
        }
    }

    private func use(_ item: ScannedWindow) {
        frameWidth = item.measurements.frameWidth
        frameTop = item.measurements.frameTopHeight
        sill = item.measurements.sillHeight
        ceiling = item.measurements.ceilingHeight
        scannedNote = item.roomName
    }

    private func assign(_ value: Double, to target: WindowTarget) {
        switch target {
        case .width: frameWidth = value
        case .top: frameTop = value
        case .sill: sill = value
        case .ceiling: ceiling = value
        case .heater: heaterTop = value
        }
    }

    private func saveWindow() {
        guard let measurements else { return }
        let trimmed = windowName.trimmingCharacters(in: .whitespacesAndNewlines)
        let updated = SavedWindow(id: editingWindow?.id ?? UUID(),
                                  date: editingWindow?.date ?? Date(),
                                  name: trimmed.isEmpty ? String(localized: "Window") : trimmed,
                                  measurements: measurements, preferences: preferences,
                                  projectID: editingWindow?.projectID)
        if store.save(window: updated) {
            settings.success()
            savedMessage = true
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// One measured length: type it, or tap the camera to measure it.
struct LengthInputRow: View {
    @EnvironmentObject private var settings: AppSettings
    let title: String
    let hint: String
    @Binding var value: Double?
    let onMeasure: (() -> Void)?

    init(title: String, hint: String, value: Binding<Double?>, onMeasure: (() -> Void)? = nil) {
        self.title = title
        self.hint = hint
        self._value = value
        self.onMeasure = onMeasure
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 8)
                TextField(unitName, value: displayValue, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 86)
                Text(unitName)
                    .foregroundStyle(.secondary)
                if let onMeasure {
                    Button(action: onMeasure) {
                        Image(systemName: "camera.viewfinder")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(String(localized: "Measure with the camera: \(title)"))
                }
            }
            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let value {
                Text(settings.otherLength(value))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var unitName: String { settings.unitSystem == .metric ? "cm" : settings.lengthStyle.inchName }

    /// The value in centimetres or inches while typing; stored in metres.
    private var displayValue: Binding<Double?> {
        let metric = settings.unitSystem == .metric
        return Binding(
            get: { value.map { metric ? ($0 * 1000).rounded() / 10 : LengthFormat.inchesValue($0) } },
            set: { newValue in value = newValue.map { metric ? $0 / 100 : LengthFormat.metres(fromInches: $0) } }
        )
    }
}

extension AppSettings {
    /// Where the bottom of a curtain ends, in words.
    func hemDescription(_ height: Double) -> String {
        if height < -0.004 { return String(localized: "lying \(length(-height)) on the floor") }
        if height < 0.015 { return String(localized: "just above the floor") }
        return String(localized: "\(length(height)) above the floor")
    }
}

/// A window from a saved room scan, ready to fill in the window helper.
struct ScannedWindow: Identifiable {
    let id: UUID
    let roomName: String
    let title: String
    let measurements: WindowMeasurements
}
