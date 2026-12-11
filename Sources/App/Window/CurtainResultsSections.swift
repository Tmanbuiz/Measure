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
                    Text("\(settings.inches(best.lengthMetres)) long (\(settings.centimetres(best.lengthMetres)))")
                        .font(.title3.weight(.bold))
                    Text("Put the top of the rod \(settings.productSize(best.rodTop)) from the floor, \(settings.length(best.rodTop - measurements.frameTopHeight)) above the frame. The curtains will end \(settings.hemDescription(best.hemHeight)).")
                        .font(.callout)
                }
                .padding(.vertical, 4)
            } else {
                Text("None of the usual lengths fit this window. You'd need curtains about \(settings.inches(LengthFormat.metres(fromInches: plan.idealLengthInches), fraction: 2)) long, or a longer pair taken up.")
            }
        } header: {
            Text("Curtain length")
        } footer: {
            Text("With the rod where you planned it (\(settings.length(plan.plannedRodTop)) up), the exact length would be \(settings.inches(LengthFormat.metres(fromInches: plan.idealLengthInches), fraction: 4)).")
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
                LabeledContent("Adjustable rod to buy", value: "\(range.lowerBound)–\(range.upperBound) \(settings.lengthStyle.inchName)")
            }
            LabeledContent("Top of rod", value: String(localized: "\(settings.productSize(plan.plannedRodTop)) up"))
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
            return String(localized: "Add the sill height to plan this style. The sizes below are for floor length for now.")
        case .heaterRaisedHem(let height):
            return String(localized: "The plan places the curtain hem \(settings.length(height)) above the floor as a precaution. The 30 cm buffer is only a planning guide; follow your heater manufacturer's minimum fabric clearances and local safety requirements.")
        case .rodLimitedByCeiling(let maxRodTop):
            return String(localized: "The ceiling leaves room for the top of the rod up to \(settings.length(maxRodTop)) from the floor.")
        case .noRoomAboveFrame:
            return String(localized: "There's no room above the frame for a rod. Check the ceiling height.")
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
                Text("\(settings.inches(option.lengthMetres)) (\(settings.centimetres(option.lengthMetres)))")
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
            if above < 0.005 {
                return String(localized: "With the rod top level with the frame, ends \(settings.hemDescription(option.hemHeight)).")
            }
            return String(localized: "With the rod top \(settings.length(above)) above the frame, ends \(settings.hemDescription(option.hemHeight)).")
        case .tooShort:
            return String(localized: "Too short: even with the rod at the frame, ends \(settings.hemDescription(option.hemHeight)).")
        case .tooLong:
            return String(localized: "Too long: even with the rod as high as it can go, ends \(settings.hemDescription(option.hemHeight)).")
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
                Text(String(localized: "\(option.packs) packs of 2") + " · " + String(localized: "\(option.fullness.decimal(1))× fullness"))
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
        case .best: return String(localized: "Best")
        case .good: return String(localized: "Fits")
        case .tooShort: return String(localized: "Too short")
        case .tooLong: return String(localized: "Too long")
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
