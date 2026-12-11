import SwiftUI

enum Theme {
    /// WianTribe mint.
    static let accent = Color(red: 0.25, green: 0.78, blue: 0.64)
    /// Measuring lines and points: bright so they show up on any surface.
    static let line = UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1)
    static let lineColor = Color(uiColor: line)
    static let warning = Color.orange
    /// The see-through "Will it fit?" box and its outline.
    static let fitFill = UIColor(red: 0.25, green: 0.78, blue: 0.64, alpha: 1)
    static let fitEdge = UIColor.white
}

/// A big reading with the other units underneath.
struct ReadingView: View {
    let value: String
    let other: String?
    var caption: String? = nil

    var body: some View {
        VStack(spacing: 2) {
            if let caption {
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            Text(value)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            if let other {
                Text(other)
                    .font(.title3.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A small label and value pair used under readings.
struct DetailChip: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 1) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
        }
        .frame(minWidth: 64)
    }
}

/// Orange note with a warning sign.
struct WarningRow: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
        }
        .font(.callout)
    }
}
