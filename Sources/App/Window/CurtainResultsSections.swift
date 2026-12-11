import SwiftUI

/// The curtain, rod and blind sizes for a window, as form sections.
struct CurtainResultsSections: View {
    @EnvironmentObject private var settings: AppSettings
    let measurements: WindowMeasurements
    let preferences: CurtainPreferences

    init(measurements: WindowMeasurements, preferences: CurtainPreferences) {
        self.measurements = measurements
        self.preferences = preferences
    }

    var body: some View {
        let plan = CurtainPlanner.plan(measurements, preferences)

        if !plan.warnings.isEmpty {
            Section {
                ForEach(plan.warnings.indices, id: \.self) { index in
                    WarningRow(text: text(for: plan.warnings[index]))
                }
            }
        }

        Section {
            if let best = plan.bestLength {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Best fit")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.accent)
                        .textCase(.uppercase)
                    Text("\(LengthFormat.inches(best.lengthMetres)) long (\(LengthFormat.centimetres(best.lengthMetres)))")
                        .font(.title3.weight(.bold))
                    Text("Put the top of the rod \(settings.productSize(best.rodTop)) from the floor, \(settings.length(best.rodTop - measurements.frameTopHeight)) above the frame. The curtains will end \(settings.hemDescription(best.hemHeight)).")
                        .font(.callout)
                }
                .padding(.vertical, 4)
            } else {
                Text("None of the usual lengths fit this window. You'd need curtains about \(LengthFormat.inches(LengthFormat.metres(fromInches: plan.idealLengthInches), fraction: 2)) long, or a longer pair taken up.")
            }
        } header: {
            Text("Curtain length")
        } footer: {
            Text("With the rod where you planned it (\(settings.length(plan.plannedRodTop)) up), the exact length would be \(LengthFormat.inches(LengthFormat.metres(fromInches: plan.idealLengthInches), fraction: 4)).")
        }

        Section("All lengths") {
            ForEach(plan.lengths) { option in
                LengthOptionRow(option: option, frameTop: measurements.frameTopHeight)
            }
        }

        Section {
            ForEach(plan.widths) { option in
                WidthOptionRow(option: option)
            }
        } header: {
            Text("How many panels")
        } footer: {
            Text("A listing like \"42W x 84L (2 Panels)\" means each panel is 42 in wide. Fullness compares all the panels together with the window width; 2× looks full when closed.")
        }

        Section("Curtain rod") {
            LabeledContent("Rod length", value: settings.productSize(plan.rodLength))
            if let range = plan.rodRangeInches {
                LabeledContent("Adjustable rod to buy", value: "\(range.lowerBound)–\(range.upperBound) in")
            }
            LabeledContent("Top of rod", value: "\(settings.productSize(plan.plannedRodTop)) up")
            if plan.needsCenterSupport {
                Label("Get a rod with a centre support bracket so it doesn't sag in the middle.", systemImage: "info.circle")
                    .font(.callout)
            }
        }

        Section {
            LabeledContent("Width", value: settings.productSize(plan.blindOutsideMount.width))
            if let height = plan.blindOutsideMount.height {
                LabeledContent("Height", value: settings.productSize(height))
            }
        } header: {
            Text("Blind or shade over the frame")
        } footer: {
            Text("This covers the frame with 4 cm to spare on each side. For a blind inside the frame, measure the inside width at the top, middle and bottom and order the smallest.")
        }
    }

    private func text(for warning: CurtainWarning) -> String {
        switch warning {
        case .needsSillHeight:
            return "Add the sill height to plan this style. The sizes below are for floor length for now."
        case .heaterRaisedHem(let height):
            return "Curtains shouldn't hang over an electric baseboard heater, so these end \(settings.length(height)) up, 30 cm above the heater."
        case .rodLimitedByCeiling(let maxRodTop):
            return "The ceiling leaves room for the top of the rod up to \(settings.length(maxRodTop)) from the floor."
        case .noRoomAboveFrame:
            return "There's no room above the frame for a rod. Check the ceiling height."
        }
    }
}

struct LengthOptionRow: View {
    @EnvironmentObject private var settings: AppSettings
    let option: LengthOption
    let frameTop: Double

    init(option: LengthOption, frameTop: Double) {
        self.option = option
        self.frameTop = frameTop
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(LengthFormat.inches(option.lengthMetres)) (\(LengthFormat.centimetres(option.lengthMetres)))")
                    .font(.body.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            FitBadge(fit: option.fit)
        }
        .opacity(option.fit == .tooShort || option.fit == .tooLong ? 0.6 : 1)
    }

    private var detail: String {
        switch option.fit {
        case .best, .good:
            let above = option.rodTop - frameTop
            let rod = above < 0.005 ? "rod top level with the frame" : "rod top \(settings.length(above)) above the frame"
            return "With the \(rod), ends \(settings.hemDescription(option.hemHeight))."
        case .tooShort:
            return "Too short: even with the rod at the frame, ends \(settings.hemDescription(option.hemHeight))."
        case .tooLong:
            return "Too long: even with the rod as high as it can go, ends \(settings.hemDescription(option.hemHeight))."
        }
    }
}

struct WidthOptionRow: View {
    let option: WidthOption

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(option.panelWidthInches)) in panels × \(option.panels)")
                    .font(.body.weight(.semibold))
                Text("\(option.packs) \(option.packs == 1 ? "pack" : "packs") of 2 · \(String(format: "%.1f", option.fullness))× fullness")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !option.closesAcrossRod {
                Text("Won't close fully")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.warning)
            }
        }
    }
}

struct FitBadge: View {
    let fit: LengthFit

    var body: some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private var title: String {
        switch fit {
        case .best: return "Best"
        case .good: return "Fits"
        case .tooShort: return "Too short"
        case .tooLong: return "Too long"
        }
    }

    private var color: Color {
        switch fit {
        case .best: return Theme.accent
        case .good: return .green
        case .tooShort, .tooLong: return Theme.warning
        }
    }
}
