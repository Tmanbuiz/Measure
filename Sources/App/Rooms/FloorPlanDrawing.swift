import SwiftUI
import UIKit

extension PlanSegment.Kind {
    var localizedTitle: String {
        switch self {
        case .wall: return String(localized: "Wall")
        case .door: return String(localized: "Door")
        case .window: return String(localized: "Window")
        case .opening: return String(localized: "Opening")
        }
    }

    var color: Color {
        switch self {
        case .wall: return .primary
        case .door: return .orange
        case .window: return .blue
        case .opening: return .green
        }
    }

    var pdfColor: UIColor {
        switch self {
        case .wall: return .black
        case .door: return .systemOrange
        case .window: return .systemBlue
        case .opening: return .systemGreen
        }
    }
}

/// The floor plan seen from above, scaled to fit, with wall lengths.
struct FloorPlanView: View {
    let plan: FloorPlan
    let formatLength: (Double) -> String
    var showLabels = true

    var body: some View {
        Canvas { context, size in
            let padding: Double = showLabels ? 56 : 6
            let layout = PlanLayout(plan: plan, width: Double(size.width), height: Double(size.height), padding: padding)
            func point(_ p: Vec2) -> CGPoint {
                let mapped = layout.map(p)
                return CGPoint(x: mapped.x, y: mapped.y)
            }

            for object in plan.objects {
                var path = Path()
                path.addLines(object.corners.map(point))
                path.closeSubpath()
                context.fill(path, with: .color(Color.secondary.opacity(0.15)))
                context.stroke(path, with: .color(Color.secondary.opacity(0.45)), lineWidth: 1)
            }

            for wall in plan.walls {
                var path = Path()
                path.move(to: point(wall.start))
                path.addLine(to: point(wall.end))
                context.stroke(path, with: .color(.primary), style: StrokeStyle(lineWidth: showLabels ? 4 : 2, lineCap: .round))
            }

            for segment in plan.openingsAndFixtures {
                var path = Path()
                path.move(to: point(segment.start))
                path.addLine(to: point(segment.end))
                context.stroke(path, with: .color(segment.kind.color), style: StrokeStyle(lineWidth: showLabels ? 6 : 3, lineCap: .butt))
            }

            guard showLabels, let box = plan.bounds else { return }
            let centre = point(Vec2((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2))
            for wall in plan.walls where wall.length >= 0.3 {
                let label = context.resolve(Text(formatLength(wall.length))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary))
                let size = label.measure(in: CGSize(width: 240, height: 60))
                let position = WallLabel.position(start: point(wall.start), end: point(wall.end), centre: centre,
                                                  labelSize: size, gap: 8)
                context.draw(label, at: position)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Floor plan with \(plan.walls.count) walls")
    }
}

/// A one-page PDF of the floor plan, for sharing with a landlord, contractor or store.
enum FloorPlanPDF {
    static func write(plan: FloorPlan, title: String, details: [String], formatLength: @escaping (Double) -> String,
                      to url: URL) throws {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        try renderer.writePDF(to: url) { context in
            context.beginPage()
            let cg = context.cgContext

            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            (title as NSString).draw(at: CGPoint(x: 40, y: 40), withAttributes: titleAttributes)

            let detailAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.darkGray
            ]
            var y: CGFloat = 76
            for line in details {
                (line as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: detailAttributes)
                y += 16
            }

            let area = CGRect(x: 40, y: y + 12, width: page.width - 80, height: page.height - y - 12 - 80)
            let layout = PlanLayout(plan: plan, width: Double(area.width), height: Double(area.height), padding: 40)
            func point(_ p: Vec2) -> CGPoint {
                let mapped = layout.map(p)
                return CGPoint(x: area.minX + CGFloat(mapped.x), y: area.minY + CGFloat(mapped.y))
            }

            cg.setFillColor(UIColor(white: 0.92, alpha: 1).cgColor)
            cg.setStrokeColor(UIColor(white: 0.65, alpha: 1).cgColor)
            cg.setLineWidth(0.8)
            for object in plan.objects {
                cg.beginPath()
                cg.addLines(between: object.corners.map(point))
                cg.closePath()
                cg.drawPath(using: .fillStroke)
            }

            cg.setLineCap(.round)
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineWidth(4)
            for wall in plan.walls {
                cg.move(to: point(wall.start))
                cg.addLine(to: point(wall.end))
            }
            cg.strokePath()

            cg.setLineCap(.butt)
            cg.setLineWidth(6)
            for segment in plan.openingsAndFixtures {
                cg.setStrokeColor(segment.kind.pdfColor.cgColor)
                cg.move(to: point(segment.start))
                cg.addLine(to: point(segment.end))
                cg.strokePath()
            }

            let labelAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: UIColor.darkGray
            ]
            if let box = plan.bounds {
                let centre = point(Vec2((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2))
                for wall in plan.walls where wall.length >= 0.3 {
                    let text = formatLength(wall.length) as NSString
                    let size = text.size(withAttributes: labelAttributes)
                    let middle = WallLabel.position(start: point(wall.start), end: point(wall.end), centre: centre,
                                                    labelSize: size, gap: 6)
                    text.draw(at: CGPoint(x: middle.x - size.width / 2, y: middle.y - size.height / 2),
                              withAttributes: labelAttributes)
                }
            }

            var legendX: CGFloat = 40
            let legendY = page.height - 58
            for kind in PlanSegment.Kind.allCases {
                cg.setStrokeColor(kind.pdfColor.cgColor)
                cg.setLineWidth(kind == .wall ? 4 : 6)
                cg.move(to: CGPoint(x: legendX, y: legendY + 6))
                cg.addLine(to: CGPoint(x: legendX + 22, y: legendY + 6))
                cg.strokePath()
                let name = kind.localizedTitle as NSString
                name.draw(at: CGPoint(x: legendX + 28, y: legendY), withAttributes: detailAttributes)
                legendX += 28 + name.size(withAttributes: detailAttributes).width + 22
            }
            let footer = String(localized: "Measured with WianTribe Measure. Phone scans are close but not exact; check key sizes with a tape measure.") as NSString
            footer.draw(at: CGPoint(x: 40, y: page.height - 34), withAttributes: [
                .font: UIFont.systemFont(ofSize: 9),
                .foregroundColor: UIColor.gray
            ])
        }
    }
}

/// Where to put a wall's length label: just outside the wall, on the side away from the middle of the room,
/// far enough out that the text doesn't cross the wall.
enum WallLabel {
    static func position(start: CGPoint, end: CGPoint, centre: CGPoint, labelSize: CGSize, gap: CGFloat) -> CGPoint {
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let length = max(hypot(end.x - start.x, end.y - start.y), 0.001)
        var normalX = -(end.y - start.y) / length
        var normalY = (end.x - start.x) / length
        if normalX * (middle.x - centre.x) + normalY * (middle.y - centre.y) < 0 {
            normalX = -normalX
            normalY = -normalY
        }
        let distance = gap + abs(normalX) * labelSize.width / 2 + abs(normalY) * labelSize.height / 2
        return CGPoint(x: middle.x + normalX * distance, y: middle.y + normalY * distance)
    }
}
