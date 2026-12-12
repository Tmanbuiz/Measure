import SwiftUI
import UIKit

/// A small, readable report for sharing measurements or a curtain shopping list.
enum MeasureReport {
    static func measurement(_ record: MeasurementRecord, settings: AppSettings, photo: UIImage?) -> URL? {
        let reading = record.kind == .area ? settings.bothAreas(record.value) : settings.bothLengths(record.value)
        var rows: [(String, String)] = [(String(localized: "Reading"), reading), (String(localized: "Type"), record.kind.localizedTitle)]
        if let across = record.horizontal { rows.append((String(localized: "Across"), settings.length(across))) }
        if let height = record.vertical { rows.append((String(localized: "Rise / fall"), settings.length(height))) }
        if let angle = record.angleFromLevel { rows.append((String(localized: "Angle"), angle.decimal(1) + "°")) }
        if let perimeter = record.perimeter { rows.append((String(localized: "Perimeter"), settings.length(perimeter))) }
        if let samples = record.samples, let spread = record.spread {
            rows.append((String(localized: "Repeat readings"), String(samples)))
            rows.append((String(localized: "Half-range (not accuracy)"), "± \(settings.length(spread))"))
        }
        rows.append((String(localized: "Measured"), record.date.formatted(date: .abbreviated, time: .shortened)))
        return create(title: record.title, subtitle: String(localized: "MEASUREMENT SUMMARY"), rows: rows, image: photo)
    }

    static func window(_ record: SavedWindow, settings: AppSettings) -> URL? {
        let m = record.measurements
        let plan = CurtainPlanner.plan(m, record.preferences)
        var rows: [(String, String)] = [
            (String(localized: "Frame width"), settings.bothLengths(m.frameWidth)),
            (String(localized: "Top of frame"), settings.bothLengths(m.frameTopHeight)),
            (String(localized: "Curtain style"), record.preferences.style.localizedTitle),
            (String(localized: "Rod length"), settings.bothLengths(plan.rodLength)),
            (String(localized: "Rod top height"), settings.bothLengths(plan.plannedRodTop))
        ]
        if let best = plan.bestLength {
            rows.append((String(localized: "Curtain length"), settings.productSize(best.lengthMetres)))
        }
        if let best = plan.bestWidth {
            rows.append((String(localized: "Panels to buy"), String(best.panels)))
            rows.append((String(localized: "Two-panel packs"), String(best.packs)))
        }
        if let range = plan.rodRangeInches {
            rows.append((String(localized: "Adjustable rod"), "\(range.lowerBound)–\(range.upperBound) \(settings.lengthStyle.inchName)"))
        }
        if plan.needsCenterSupport { rows.append((String(localized: "Rod support"), String(localized: "Centre support recommended"))) }
        if let sill = m.sillHeight { rows.append((String(localized: "Sill height"), settings.bothLengths(sill))) }
        rows.append((String(localized: "Saved on"), record.date.formatted(date: .abbreviated, time: .shortened)))
        return create(title: record.name, subtitle: String(localized: "WINDOW & CURTAIN PLAN"), rows: rows, image: nil)
    }

    private static func create(title: String, subtitle: String, rows: [(String, String)], image: UIImage?) -> URL? {
        // A readable file name for whoever receives it, in a folder of its own so names never clash.
        let safeTitle = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent((safeTitle.isEmpty ? "WianTribe Measure" : safeTitle) + ".pdf")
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
                // The photo keeps its shape (a phone photo is tall), shrunk to fit the space above the footer.
                let space = CGRect(x: 40, y: y + 12, width: 530, height: 735 - (y + 12))
                if let image, space.height > 80, image.size.width > 0, image.size.height > 0 {
                    let scale = min(space.width / image.size.width, space.height / image.size.height)
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    image.draw(in: CGRect(x: space.midX - size.width / 2, y: space.minY, width: size.width, height: size.height))
                }
                let footer = String(localized: "Phone measurements are estimates. Verify critical sizes with a physical tape before cutting or ordering.") as NSString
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
