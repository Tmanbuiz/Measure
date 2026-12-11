import SwiftUI
import UIKit

/// A small, readable report for sharing measurements or a curtain shopping list.
enum MeasureReport {
    static func measurement(_ record: MeasurementRecord, settings: AppSettings, photo: UIImage?) -> URL? {
        let reading = record.kind == .area ? settings.bothAreas(record.value) : settings.bothLengths(record.value)
        var rows: [(String, String)] = [("Reading", reading), ("Type", record.kind.localizedTitle)]
        if let across = record.horizontal { rows.append(("Across", settings.length(across))) }
        if let height = record.vertical { rows.append(("Rise / fall", settings.length(height))) }
        if let angle = record.angleFromLevel { rows.append(("Angle", String(format: "%.1f°", angle))) }
        if let perimeter = record.perimeter { rows.append(("Perimeter", settings.length(perimeter))) }
        if let samples = record.samples, let spread = record.spread {
            rows.append(("Repeat readings", "\(samples)"))
            rows.append(("Half-range (not accuracy)", "± \(settings.length(spread))"))
        }
        rows.append(("Measured", record.date.formatted(date: .abbreviated, time: .shortened)))
        return create(title: record.title, subtitle: "MEASUREMENT SUMMARY", rows: rows, image: photo)
    }

    static func window(_ record: SavedWindow, settings: AppSettings) -> URL? {
        let m = record.measurements
        let plan = CurtainPlanner.plan(m, record.preferences)
        var rows: [(String, String)] = [
            ("Frame width", settings.bothLengths(m.frameWidth)),
            ("Top of frame", settings.bothLengths(m.frameTopHeight)),
            ("Curtain style", record.preferences.style.localizedTitle),
            ("Rod length", settings.bothLengths(plan.rodLength)),
            ("Rod top height", settings.bothLengths(plan.plannedRodTop))
        ]
        if let best = plan.bestLength {
            rows.append(("Curtain length", settings.productSize(best.lengthMetres)))
        }
        if let best = plan.bestWidth {
            rows.append(("Panels to buy", "\(best.panels)"))
            rows.append(("Two-panel packs", "\(best.packs)"))
        }
        if let range = plan.rodRangeInches {
            rows.append(("Adjustable rod", "\(range.lowerBound)–\(range.upperBound) inches"))
        }
        if plan.needsCenterSupport { rows.append(("Rod support", "Centre support recommended")) }
        if let sill = m.sillHeight { rows.append(("Sill height", settings.bothLengths(sill))) }
        rows.append(("Saved", record.date.formatted(date: .abbreviated, time: .shortened)))
        return create(title: record.name, subtitle: "WINDOW & CURTAIN PLAN", rows: rows, image: nil)
    }

    private static func create(title: String, subtitle: String, rows: [(String, String)], image: UIImage?) -> URL? {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("WianTribe-\(UUID().uuidString).pdf")
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let accent = UIColor(red: 0.16, green: 0.57, blue: 0.47, alpha: 1)
        let dark = UIColor(red: 0.08, green: 0.17, blue: 0.20, alpha: 1)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        do {
            try renderer.writePDF(to: file) { context in
                context.beginPage()
                let cg = context.cgContext
                cg.setFillColor(dark.cgColor)
                cg.fill(CGRect(x: 0, y: 0, width: 612, height: 150))

                let white: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11, weight: .heavy),
                    .foregroundColor: accent
                ]
                ("WIANTRIBE MEASURE" as NSString).draw(at: CGPoint(x: 40, y: 30), withAttributes: white)
                let heading: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 26, weight: .bold),
                    .foregroundColor: UIColor.white
                ]
                (title as NSString).draw(in: CGRect(x: 40, y: 58, width: 530, height: 52), withAttributes: heading)
                let subtitleStyle: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: UIColor(white: 0.82, alpha: 1)
                ]
                (subtitle as NSString).draw(at: CGPoint(x: 40, y: 124), withAttributes: subtitleStyle)
                let keyStyle: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: UIColor.darkGray
                ]
                let valueStyle: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .semibold),
                    .foregroundColor: dark
                ]
                var y: CGFloat = 178
                for (label, value) in rows {
                    (label as NSString).draw(in: CGRect(x: 40, y: y, width: 190, height: 28), withAttributes: keyStyle)
                    (value as NSString).draw(in: CGRect(x: 238, y: y, width: 330, height: 28), withAttributes: valueStyle)
                    cg.setStrokeColor(UIColor(white: 0.88, alpha: 1).cgColor)
                    cg.setLineWidth(0.5)
                    cg.move(to: CGPoint(x: 40, y: y + 29))
                    cg.addLine(to: CGPoint(x: 572, y: y + 29))
                    cg.strokePath()
                    y += 35
                }
                if let image, y < 590, image.size.height > 0 {
                    let width: CGFloat = 530
                    let height = min(210, width * image.size.height / image.size.width)
                    image.draw(in: CGRect(x: 40, y: y + 12, width: width, height: height))
                }
                let footer = "Phone measurements are estimates. Verify critical sizes with a physical tape before cutting or ordering." as NSString
                footer.draw(in: CGRect(x: 40, y: 747, width: 530, height: 30), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 9),
                    .foregroundColor: UIColor.gray
                ])
            }
            return file
        } catch {
            return nil
        }
    }
}
