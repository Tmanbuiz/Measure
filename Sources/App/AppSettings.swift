import SwiftUI
import UIKit

/// The person's choices, kept between launches.
final class AppSettings: ObservableObject {
    @Published var unitSystem: UnitSystem {
        didSet { defaults.set(unitSystem.rawValue, forKey: Keys.unitSystem) }
    }
    /// Smallest step for inches: 8 means eighths, 16 means sixteenths.
    @Published var inchFraction: Int {
        didSet { defaults.set(inchFraction, forKey: Keys.inchFraction) }
    }
    @Published var haptics: Bool {
        didSet { defaults.set(haptics, forKey: Keys.haptics) }
    }
    /// Jump the crosshair onto nearby edges and corners.
    @Published var snapToEdges: Bool {
        didSet { defaults.set(snapToEdges, forKey: Keys.snapToEdges) }
    }
    /// Show the zoomed view around the crosshair.
    @Published var showMagnifier: Bool {
        didSet { defaults.set(showMagnifier, forKey: Keys.showMagnifier) }
    }
    @Published var hasSeenTutorial: Bool {
        didSet { defaults.set(hasSeenTutorial, forKey: Keys.hasSeenTutorial) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let unitSystem = "unitSystem"
        static let inchFraction = "inchFraction"
        static let haptics = "haptics"
        static let snapToEdges = "snapToEdges"
        static let showMagnifier = "showMagnifier"
        static let hasSeenTutorial = "hasSeenTutorial"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let savedSystem = defaults.string(forKey: Keys.unitSystem).flatMap(UnitSystem.init(rawValue:))
        let localSystem: UnitSystem = Locale.current.measurementSystem == .us ? .imperial : .metric
        _unitSystem = Published(initialValue: savedSystem ?? localSystem)
        let savedFraction = defaults.integer(forKey: Keys.inchFraction)
        _inchFraction = Published(initialValue: savedFraction == 16 ? 16 : 8)
        _haptics = Published(initialValue: defaults.object(forKey: Keys.haptics) as? Bool ?? true)
        _snapToEdges = Published(initialValue: defaults.object(forKey: Keys.snapToEdges) as? Bool ?? true)
        _showMagnifier = Published(initialValue: defaults.object(forKey: Keys.showMagnifier) as? Bool ?? true)
        if let scene = ScreenshotScene.current {
            _hasSeenTutorial = Published(initialValue: scene != .tutorial)
        } else {
            _hasSeenTutorial = Published(initialValue: defaults.bool(forKey: Keys.hasSeenTutorial))
        }
    }

    /// Decimal separator from the phone's region, unit names from the app's language ("in" or "po").
    var lengthStyle: LengthStyle {
        LengthStyle(decimalSeparator: Locale.current.decimalSeparator ?? ".",
                    inchName: String(localized: "in"),
                    footName: String(localized: "ft"))
    }

    /// The length in the chosen units.
    func length(_ metres: Double) -> String {
        LengthFormat.string(metres, system: unitSystem, fraction: inchFraction, style: lengthStyle)
    }

    /// The same length in the other units, shown smaller underneath.
    func otherLength(_ metres: Double) -> String {
        LengthFormat.string(metres, system: unitSystem.other, fraction: inchFraction, style: lengthStyle)
    }

    /// Inches only, as curtain sizes are sold: "84 in".
    func inches(_ metres: Double, fraction: Int = 8) -> String {
        LengthFormat.inches(metres, fraction: fraction, style: lengthStyle)
    }

    func centimetres(_ metres: Double) -> String {
        LengthFormat.centimetres(metres, style: lengthStyle)
    }

    /// Both units, such as "2.35 m · 7′ 8½″".
    func bothLengths(_ metres: Double) -> String {
        "\(length(metres)) · \(otherLength(metres))"
    }

    /// Centimetres and inches together, for curtain and rod sizes: "226 cm (89 in)".
    func productSize(_ metres: Double) -> String {
        let cm = centimetres(metres)
        let inchText = inches(metres, fraction: 4)
        return unitSystem == .metric ? "\(cm) (\(inchText))" : "\(inchText) (\(cm))"
    }

    func area(_ squareMetres: Double) -> String {
        LengthFormat.area(squareMetres, system: unitSystem, style: lengthStyle)
    }

    func otherArea(_ squareMetres: Double) -> String {
        LengthFormat.area(squareMetres, system: unitSystem.other, style: lengthStyle)
    }

    /// A length as VoiceOver should say it, with the units in full words: "1.96 metres".
    func spokenLength(_ metres: Double) -> String {
        let formatter = MeasurementFormatter()
        formatter.unitStyle = .long
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = unitSystem == .metric ? 2 : 1
        let measurement: Measurement<UnitLength>
        switch unitSystem {
        case .metric:
            measurement = abs(metres) >= 1 ? Measurement(value: metres, unit: .meters)
                : Measurement(value: metres * 100, unit: .centimeters)
        case .imperial:
            measurement = abs(metres) >= 0.3048 ? Measurement(value: metres / 0.3048, unit: .feet)
                : Measurement(value: metres / 0.0254, unit: .inches)
        }
        return formatter.string(from: measurement)
    }

    func spokenArea(_ squareMetres: Double) -> String {
        let formatter = MeasurementFormatter()
        formatter.unitStyle = .long
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 1
        let measurement = unitSystem == .metric ? Measurement(value: squareMetres, unit: UnitArea.squareMeters)
            : Measurement(value: squareMetres * 10.763_910_4, unit: UnitArea.squareFeet)
        return formatter.string(from: measurement)
    }

    func bothAreas(_ squareMetres: Double) -> String {
        "\(area(squareMetres)) · \(otherArea(squareMetres))"
    }

    func tap() {
        guard haptics else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func warn() {
        guard haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    func success() {
        guard haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Show lengths in", selection: $settings.unitSystem) {
                        ForEach(UnitSystem.allCases) { system in
                            Text(system.localizedTitle).tag(system)
                        }
                    }
                    Picker("Inch precision", selection: $settings.inchFraction) {
                        Text("⅛ inch").tag(8)
                        Text("1/16 inch").tag(16)
                    }
                }
                Section {
                    Toggle("Snap to edges and corners", isOn: $settings.snapToEdges)
                    Toggle("Show the magnifier", isOn: $settings.showMagnifier)
                    Toggle("Vibrate when placing points", isOn: $settings.haptics)
                } header: {
                    Text("Measuring")
                } footer: {
                    Text("Snapping helps the dot land exactly on the edge of a frame. Turn it off if it jumps on patterned surfaces.")
                }
                Section {
                    Button("Show the tutorial again") {
                        settings.hasSeenTutorial = false
                        dismiss()
                    }
                }
                Section("Privacy") {
                    Text("Everything stays on your iPhone. The camera and LiDAR sensor are used only while you measure or scan, and nothing is uploaded.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    Text("Made by WianTribe Inc.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
