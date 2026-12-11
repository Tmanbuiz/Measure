import SwiftUI

/// A visual cue for beginners: width crosses the outside frame, height starts at the floor.
struct WindowMeasurementGuide: View {
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let mid = proxy.size.width / 2
                let top: CGFloat = 24
                let width: CGFloat = min(164, proxy.size.width * 0.62)
                let left = mid - width / 2
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Theme.accent, lineWidth: 5)
                        .frame(width: width, height: 108)
                        .position(x: mid, y: top + 54)
                    Rectangle()
                        .fill(Theme.accent.opacity(0.25))
                        .frame(width: width - 14, height: 94)
                        .position(x: mid, y: top + 54)
                    Rectangle()
                        .fill(Theme.accent.opacity(0.6))
                        .frame(width: 3, height: 100)
                        .position(x: mid, y: top + 54)
                    Rectangle()
                        .fill(Color.secondary.opacity(0.65))
                        .frame(height: 2)
                        .position(x: mid, y: 156)
                    Image(systemName: "arrow.left.and.right")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .position(x: mid, y: 9)
                    Text("Frame width")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .position(x: mid, y: 180)
                    Path { path in
                        path.move(to: CGPoint(x: left + width + 16, y: top))
                        path.addLine(to: CGPoint(x: left + width + 16, y: 156))
                    }
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    Image(systemName: "arrow.up.and.down")
                        .font(.callout)
                        .foregroundStyle(Theme.accent)
                        .position(x: left + width + 30, y: top + 63)
                }
            }
            .frame(height: 196)
            Text("Measure outside edge to outside edge. Heights are measured upward from the floor.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Frame width goes across the outside of the window; height is from the floor to the top edge.")
    }
}
