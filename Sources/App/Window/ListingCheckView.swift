import SwiftUI

/// Checks a curtain size from a shop listing against the measured window.
struct ListingCheckView: View {
    @EnvironmentObject private var settings: AppSettings
    let measurements: WindowMeasurements
    let preferences: CurtainPreferences

    @State private var pasted = ""
    @State private var width: Double?
    @State private var length: Double?
    @State private var panelsPerPack = 2

    init(measurements: WindowMeasurements, preferences: CurtainPreferences, initialText: String = "") {
        self.measurements = measurements
        self.preferences = preferences
        _pasted = State(initialValue: initialText)
        if let size = ListingSize.parse(initialText) {
            _width = State(initialValue: size.panelWidthInches)
            _length = State(initialValue: size.panelLengthInches)
            _panelsPerPack = State(initialValue: size.panelsPerPack)
        }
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
                        } else {
                            // An invalid or cleared product must never show an old product's result.
                            width = nil
                            length = nil
                        }
                    }
                if !pasted.isEmpty && ListingSize.parse(pasted) == nil {
                    Label("Could not read the listing sizes. Enter dimensions below.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.first ?? ""
                    DispatchQueue.main.async { pasted = text }
                }
            } header: {
                Text("From the listing")
            } footer: {
                Text("Metric and imperial listings are supported. Confirm whether sizes are per panel or per pair; unlabeled numbers are assumed to be inches.")
            }

            Section("Size") {
                inchRow("Panel width", value: $width)
                inchRow("Panel length", value: $length)
                Stepper("Panels per pack: \(panelsPerPack)", value: $panelsPerPack, in: 1...40)
            }

            if let width, width > 0, let length, length > 0 {
                let check = CurtainPlanner.check(ListingSize(panelWidthInches: width, panelLengthInches: length,
                                                             panelsPerPack: panelsPerPack),
                                                 window: measurements, preferences: preferences)
                Section {
                    Text("Buy \(check.packsNeeded) packs (\(check.panelsNeeded) panels)")
                        .font(.title3.weight(.bold))
                    ForEach(check.packOptions) { option in
                        HStack {
                            Text("\(option.packs) packs · \(option.panels) panels")
                            Spacer()
                            Text("\(option.fullness.decimal(1))× fullness")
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
                    Text("Based on \(preferences.fullness.decimal(1))× fullness for a \(settings.length(measurements.frameWidth)) wide window.")
                }

                Section("Where it ends") {
                    HStack {
                        Text("\(settings.inches(check.length.lengthMetres)) long")
                            .font(.headline)
                        Spacer()
                        FitBadge(fit: check.length.fit)
                    }
                    Text(advice(for: check.length))
                        .font(.callout)
                }
            } else {
                Section {
                    Label("Paste a product size or enter the panel width and length to see a recommendation.",
                          systemImage: "ruler")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Check a listing")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func inchRow(_ title: LocalizedStringKey, value: Binding<Double?>) -> some View {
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
            let rod = above < 0.005 ? String(localized: "level with the top of the frame")
                : String(localized: "\(settings.length(above)) above the frame")
            return String(localized: "Put the top of the rod \(settings.productSize(option.rodTop)) from the floor (\(rod)). The curtains will end \(settings.hemDescription(option.hemHeight)).")
        case .tooShort:
            return String(localized: "Too short for the style you chose. Even with the rod at the top of the frame, they'd end \(settings.hemDescription(option.hemHeight)).")
        case .tooLong:
            return String(localized: "Too long. Even with the rod as high as it can go (\(settings.length(option.rodTop)) up), they'd end \(settings.hemDescription(option.hemHeight)).")
        }
    }
}
