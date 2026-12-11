import Foundation

public enum UnitSystem: String, Codable, CaseIterable, Identifiable {
    case metric
    case imperial

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .metric: return "Metric (m, cm)"
        case .imperial: return "Imperial (ft, in)"
        }
    }

    public var other: UnitSystem { self == .metric ? .imperial : .metric }
}

/// How numbers and unit names are written in the user's language: "2.35 m" and "84 in" in English,
/// "2,35 m" and "84 po" in French.
public struct LengthStyle: Equatable {
    public var decimalSeparator: String
    /// Short name for inches: "in", or "po" (pouces) in French.
    public var inchName: String
    /// Short name for feet, used for square feet: "ft", or "pi" (pieds) in French.
    public var footName: String

    public init(decimalSeparator: String = ".", inchName: String = "in", footName: String = "ft") {
        self.decimalSeparator = decimalSeparator
        self.inchName = inchName
        self.footName = footName
    }

    public static let english = LengthStyle()

    /// Puts the user's decimal separator into a number written by `String(format:)`.
    func localize(_ text: String) -> String {
        decimalSeparator == "." ? text : text.replacingOccurrences(of: ".", with: decimalSeparator)
    }
}

public enum LengthFormat {
    public static let metresPerInch = 0.0254

    public static func inchesValue(_ metres: Double) -> Double { metres / metresPerInch }
    public static func metres(fromInches inches: Double) -> Double { inches * metresPerInch }

    /// 2.35 m, 86.4 cm. Lengths under a metre are shown in centimetres.
    public static func metric(_ metres: Double, style: LengthStyle = .english) -> String {
        let sign = metres < 0 ? "-" : ""
        let value = abs(metres)
        if value >= 1 {
            return sign + style.localize(String(format: "%.2f m", value))
        }
        return sign + style.localize(String(format: "%.1f cm", value * 100))
    }

    /// Whole or decimal centimetres, for sizes such as curtains and rods: "196 cm", "3.8 cm".
    public static func centimetres(_ metres: Double, decimals: Int = 0, style: LengthStyle = .english) -> String {
        style.localize(String(format: "%.\(max(0, decimals))f cm", metres * 100))
    }

    /// Feet and inches rounded to a fraction of an inch: 7′ 8½″, 11⅛″.
    /// `fraction` is the smallest step: 8 means eighths of an inch, 16 means sixteenths.
    public static func imperial(_ metres: Double, fraction: Int = 8) -> String {
        let sign = metres < 0 ? "-" : ""
        let step = max(1, fraction)
        let totalSteps = Int((abs(inchesValue(metres)) * Double(step)).rounded())
        let stepsPerFoot = 12 * step
        let feet = totalSteps / stepsPerFoot
        let inchSteps = totalSteps % stepsPerFoot
        let inches = inchText(steps: inchSteps, step: step)
        if feet > 0 {
            return sign + "\(feet)′ \(inches)″"
        }
        return sign + "\(inches)″"
    }

    /// Inches only, as product sizes are written: "84 in", "89¼ in".
    public static func inches(_ metres: Double, fraction: Int = 8, style: LengthStyle = .english) -> String {
        let step = max(1, fraction)
        let totalSteps = Int((abs(inchesValue(metres)) * Double(step)).rounded())
        let sign = metres < 0 ? "-" : ""
        return sign + inchText(steps: totalSteps, step: step) + " " + style.inchName
    }

    public static func string(_ metres: Double, system: UnitSystem, fraction: Int = 8,
                              style: LengthStyle = .english) -> String {
        switch system {
        case .metric: return metric(metres, style: style)
        case .imperial: return imperial(metres, fraction: fraction)
        }
    }

    /// 4.52 m² or 48.7 ft².
    public static func area(_ squareMetres: Double, system: UnitSystem, style: LengthStyle = .english) -> String {
        switch system {
        case .metric: return style.localize(String(format: "%.2f m²", squareMetres))
        case .imperial: return style.localize(String(format: "%.1f ", squareMetres * 10.763_910_4)) + style.footName + "²"
        }
    }

    /// "8", "8½", "½", "8 3/16".
    static func inchText(steps: Int, step: Int) -> String {
        let whole = steps / step
        var numerator = steps % step
        var denominator = step
        if numerator == 0 {
            return "\(whole)"
        }
        let divisor = gcd(numerator, denominator)
        numerator /= divisor
        denominator /= divisor
        let fractionText = vulgarFraction(numerator, denominator) ?? "\(numerator)/\(denominator)"
        if whole == 0 {
            return fractionText
        }
        let joiner = vulgarFraction(numerator, denominator) == nil ? " " : ""
        return "\(whole)\(joiner)\(fractionText)"
    }

    static func vulgarFraction(_ numerator: Int, _ denominator: Int) -> String? {
        switch (numerator, denominator) {
        case (1, 2): return "½"
        case (1, 4): return "¼"
        case (3, 4): return "¾"
        case (1, 8): return "⅛"
        case (3, 8): return "⅜"
        case (5, 8): return "⅝"
        case (7, 8): return "⅞"
        default: return nil
        }
    }

    static func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            (x, y) = (y, x % y)
        }
        return max(x, 1)
    }
}
