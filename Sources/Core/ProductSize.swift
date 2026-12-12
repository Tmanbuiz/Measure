import Foundation

/// A furniture or appliance size copied from a store listing, such as `84"W x 36"D x 34"H`,
/// `Overall: 34'' H x 84'' W x 36'' D`, `213 x 91 x 86 cm`, `Width: 84 in, Depth: 36 in, Height: 34 in`
/// or an `8' x 10'` rug. All sizes are in metres.
public struct ProductSize: Equatable {
    /// Side to side.
    public var width: Double
    /// Front to back.
    public var depth: Double
    /// Floor to top. A thin placeholder when the listing gave only two sizes (see `isFlat`).
    public var height: Double
    /// True when the listing gave only two sizes, such as a rug.
    public var isFlat: Bool

    public init(width: Double, depth: Double, height: Double, isFlat: Bool = false) {
        self.width = width
        self.depth = depth
        self.height = height
        self.isFlat = isFlat
    }

    /// Height used for flat items like rugs.
    public static let flatHeight = 0.02

    /// Reads a size from listing text. Letters next to the numbers (W, D, H, L or the words) say which size is which,
    /// in any order; without them the order is width × depth × height, as North American stores list it.
    /// A number without a unit takes the unit written after the following numbers ("84 x 36 x 34 in"), otherwise inches.
    public static func parse(_ text: String) -> ProductSize? {
        let text = normalized(text)
        var dims: [(value: Double, unit: String?, axis: Axis?)] = []
        if let groups = firstMatch(sequencePattern, in: text) {
            for item in 0..<3 {
                let g = Array(groups[(item * 5)..<(item * 5 + 5)])
                guard let number = g[1], let value = Double(number) else { continue }
                let unit = (g[2] ?? g[4])?.lowercased()
                dims.append((value, unit, Axis(label: g[0] ?? g[3])))
            }
        } else {
            for groups in allMatches(labelledPattern, in: text) {
                guard let number = groups[1], let value = Double(number) else { continue }
                dims.append((value, groups[2]?.lowercased(), Axis(label: groups[0])))
            }
        }
        guard dims.count >= 2 else { return nil }

        // Fill in missing units from the next number that has one, then the previous one, then inches.
        var metres: [(value: Double, axis: Axis?)] = []
        for (index, dim) in dims.enumerated() {
            let unit = dim.unit
                ?? dims[(index + 1)...].first(where: { $0.unit != nil })?.unit
                ?? dims[..<index].last(where: { $0.unit != nil })?.unit
                ?? "in"
            guard let factor = metresPerUnit[unit] else { return nil }
            metres.append((dim.value * factor, dim.axis))
        }

        var labelled: [Axis: Double] = [:]
        for item in metres {
            if let axis = item.axis, labelled[axis] == nil { labelled[axis] = item.value }
        }
        var unlabelled = metres.filter { $0.axis == nil }.map { $0.value }
        // "L x W x H" (common in Europe and for sofas) means length side to side, and width front to back.
        var width: Double?
        var depth: Double?
        if let length = labelled[.length] {
            width = length
            depth = labelled[.depth] ?? labelled[.width]
        } else {
            width = labelled[.width]
            depth = labelled[.depth]
        }
        var height = labelled[.height]
        if width == nil, !unlabelled.isEmpty { width = unlabelled.removeFirst() }
        if depth == nil, !unlabelled.isEmpty { depth = unlabelled.removeFirst() }
        if height == nil, metres.count == 3, !unlabelled.isEmpty { height = unlabelled.removeFirst() }

        guard let width, let depth, (0.01...10).contains(width), (0.01...10).contains(depth) else { return nil }
        if let height {
            guard (0.005...5).contains(height) else { return nil }
            return ProductSize(width: width, depth: depth, height: height)
        }
        return ProductSize(width: width, depth: depth, height: flatHeight, isFlat: true)
    }

    // MARK: Reading the text

    enum Axis {
        case width, depth, height, length

        init?(label: String?) {
            switch label?.lowercased() {
            case "width", "wide", "w": self = .width
            case "depth", "deep", "d": self = .depth
            case "height", "high", "tall", "h": self = .height
            case "length", "long", "l": self = .length
            default: return nil
            }
        }
    }

    private static let metresPerUnit: [String: Double] = [
        "mm": 0.001, "cm": 0.01, "m": 1,
        "in": 0.0254, "inch": 0.0254, "inches": 0.0254, "\"": 0.0254,
        "ft": 0.3048, "feet": 0.3048, "foot": 0.3048, "'": 0.3048
    ]

    private static let number = #"(\d+(?:\.\d+)?)"#
    private static let unit = #"(mm|cm|m(?![a-z])|inches|inch|in(?![a-z])|feet|foot|ft|"|')"#
    private static let label = #"(?<![a-z])(width|wide|w|depth|deep|d|height|high|tall|h|length|long|l)(?![a-z])"#
    /// One size: an optional label, the number, an optional unit, an optional label after it, an optional unit.
    private static let item = "(?:\(label)\\s*[:.]?\\s*)?\(number)\\s*\(unit)?\\s*(?:\(label))?(?:\\s*\(unit))?"
    private static let separator = #"\s*(?:x|×|\*|by)\s*"#
    /// Two or three sizes joined by "x": "84 x 36 x 34 in".
    private static let sequencePattern = "\(item)\(separator)\(item)(?:\(separator)\(item))?"
    /// Sizes written as words: "Width: 84 in, Depth: 36 in".
    private static let labelledPattern = "(?<![a-z])(width|depth|height|length)\\s*[:=]?\\s*\(number)\\s*\(unit)?"

    /// Straight quotes for inches and feet, and a decimal point in "20,5 cm".
    private static func normalized(_ text: String) -> String {
        var text = text
        for (from, to) in [("''", "\""), ("″", "\""), ("”", "\""), ("“", "\""), ("′", "'"), ("’", "'")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        return text.replacingOccurrences(of: #"(\d),(\d{1,2})(?!\d)"#, with: "$1.$2", options: .regularExpression)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String?]? {
        allMatches(pattern, in: text).first
    }

    private static func allMatches(_ pattern: String, in text: String) -> [[String?]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).map { match in
            (1..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
        }
    }
}
