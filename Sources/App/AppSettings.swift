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

    private let defaults: UserDefaults

    private enum Keys {
        static let unitSystem = "unitSystem"
        static let inchFraction = "inchFraction"
        static let haptics = "haptics"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let savedSystem = defaults.string(forKey: Keys.unitSystem).flatMap(UnitSystem.init(rawValue:))
        let localSystem: UnitSystem = Locale.current.measurementSystem == .us ? .imperial : .metric
        _unitSystem = Published(initialValue: savedSystem ?? localSystem)
        let savedFraction = defaults.integer(forKey: Keys.inchFraction)
        _inchFraction = Published(initialValue: savedFraction == 16 ? 16 : 8)
        _haptics = Published(initialValue: defaults.object(forKey: Keys.haptics) as? Bool ?? true)
    }

    /// The length in the chosen units.
    func length(_ metres: Double) -> String {
        LengthFormat.string(metres, system: unitSystem, fraction: inchFraction)
    }

    /// The same length in the other units, shown smaller underneath.
    func otherLength(_ metres: Double) -> String {
        LengthFormat.string(metres, system: unitSystem.other, fraction: inchFraction)
    }

    /// Both units, such as "2.35 m · 7′ 8½″".
    func bothLengths(_ metres: Double) -> String {
        "\(length(metres)) · \(otherLength(metres))"
    }

    /// Centimetres and inches together, for curtain and rod sizes: "226 cm (89 in)".
    func productSize(_ metres: Double) -> String {
        let cm = LengthFormat.centimetres(metres)
        let inches = LengthFormat.inches(metres, fraction: 4)
        return unitSystem == .metric ? "\(cm) (\(inches))" : "\(inches) (\(cm))"
    }

    func area(_ squareMetres: Double) -> String {
        LengthFormat.area(squareMetres, system: unitSystem)
    }

    func bothAreas(_ squareMetres: Double) -> String {
        "\(LengthFormat.area(squareMetres, system: unitSystem)) · \(LengthFormat.area(squareMetres, system: unitSystem.other))"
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
                            Text(system.title).tag(system)
                        }
                    }
                    Picker("Inch precision", selection: $settings.inchFraction) {
                        Text("⅛ inch").tag(8)
                        Text("1/16 inch").tag(16)
                    }
                }
                Section {
                    Toggle("Vibrate when placing points", isOn: $settings.haptics)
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
