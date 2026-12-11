import SwiftUI

/// Checks a curtain size from a shop listing against the measured window.
struct ListingCheckView: View {
    @EnvironmentObject private var settings: AppSettings
    let measurements: WindowMeasurements
    let preferences: CurtainPreferences

    @State private var pasted = ""
    @State private var width: Double? = 42
    @State private var length: Double? = 84
    @State private var panelsPerPack = 2

    init(measurements: WindowMeasurements, preferences: CurtainPreferences) {
        self.measurements = measurements
        self.preferences = preferences
    }

    var body: some View {
        Form {
            Section {
                TextField("Paste the size, such as 42W x 84L (2 Panels)", text: $pasted)
                    .autocorrectionDisabled()
                    .onChange(of: pasted) { _, text in
                        if let size = ListingSize.parse(text) {
                            width = size.panelWidthInches
                            length = size.panelLengthInches
                            panelsPerPack = size.panelsPerPack
                        }
                    }
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.first ?? ""
                    DispatchQueue.main.async { pasted = text }
                }
            } header: {
                Text("From the listing")
            } footer: {
                Text("Or type the numbers below. Sizes in listings are usually per panel, in inches.")
            }

            Section("Size") {
                inchRow("Panel width", value: $width)
                inchRow("Panel length", value: $length)
                Stepper("Panels per pack: \(panelsPerPack)", value: $panelsPerPack, in: 1...6)
            }

            if let width, width > 0, let length, length > 0 {
                let check = CurtainPlanner.check(ListingSize(panelWidthInches: width, panelLengthInches: length,
                                                             panelsPerPack: panelsPerPack),
                                                 window: measurements, preferences: preferences)
                Section {
                    Text("Buy \(check.packsNeeded) \(check.packsNeeded == 1 ? "pack" : "packs") (\(check.panelsNeeded) panels)")
                        .font(.title3.weight(.bold))
                    ForEach(check.packOptions) { option in
                        HStack {
                            Text("\(option.packs) \(option.packs == 1 ? "pack" : "packs") · \(option.panels) panels")
                            Spacer()
                            Text("\(String(format: "%.1f", option.fullness))× fullness")
                                .foregroundStyle(.secondary)
                            if !option.closesAcrossRod {
                                Text("won't close")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.warning)
                            }
                        }
                        .font(.callout)
                    }
                } header: {
                    Text("How many to buy")
                } footer: {
                    Text("Based on \(String(format: "%.1f", preferences.fullness))× fullness for a \(settings.length(measurements.frameWidth)) wide window.")
                }

                Section("Where it ends") {
                    HStack {
                        Text("\(LengthFormat.inches(check.length.lengthMetres)) long")
                            .font(.headline)
                        Spacer()
                        FitBadge(fit: check.length.fit)
                    }
                    Text(advice(for: check.length))
                        .font(.callout)
                }
            }
        }
        .navigationTitle("Check a listing")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func inchRow(_ title: String, value: Binding<Double?>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("in", value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
            Text("in")
                .foregroundStyle(.secondary)
        }
    }

    private func advice(for option: LengthOption) -> String {
        let above = option.rodTop - measurements.frameTopHeight
        switch option.fit {
        case .best, .good:
            let rod = above < 0.005 ? "level with the top of the frame" : "\(settings.length(above)) above the frame"
            return "Put the top of the rod \(settings.productSize(option.rodTop)) from the floor (\(rod)). The curtains will end \(settings.hemDescription(option.hemHeight))."
        case .tooShort:
            return "Too short for the style you chose. Even with the rod at the top of the frame, they'd end \(settings.hemDescription(option.hemHeight))."
        case .tooLong:
            return "Too long. Even with the rod as high as it can go (\(settings.length(option.rodTop)) up), they'd end \(settings.hemDescription(option.hemHeight))."
        }
    }
}
