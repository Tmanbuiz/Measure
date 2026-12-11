import Foundation

// Names for the measuring maths' types in the user's language. The maths in Sources/Core
// stays in English so it can be tested without the app; the screens use these instead.

extension Double {
    /// The number with a fixed count of decimals and the user's decimal separator: "1.5" or "1,5".
    func decimal(_ digits: Int) -> String {
        formatted(.number.precision(.fractionLength(digits)).grouping(.never))
    }
}

extension UnitSystem {
    var localizedTitle: String {
        switch self {
        case .metric: return String(localized: "Metric (m, cm)")
        case .imperial: return String(localized: "Imperial (ft, in)")
        }
    }
}

extension CurtainStyle {
    var localizedTitle: String {
        switch self {
        case .floor: return String(localized: "Floor length")
        case .belowSill: return String(localized: "Below the sill")
        case .sill: return String(localized: "Sill length")
        }
    }
}

extension CurtainHeading {
    var localizedTitle: String {
        switch self {
        case .grommet: return String(localized: "Grommets")
        case .rodPocket: return String(localized: "Rod pocket")
        case .rings: return String(localized: "Rings or clips")
        }
    }
}

extension PlanObject {
    /// Room scans save furniture names in English ("Washer dryer"); show them in the user's language.
    var localizedName: String {
        switch name {
        case "Storage": return String(localized: "Storage")
        case "Refrigerator": return String(localized: "Refrigerator")
        case "Stove": return String(localized: "Stove")
        case "Bed": return String(localized: "Bed")
        case "Sink": return String(localized: "Sink")
        case "Washer dryer": return String(localized: "Washer dryer")
        case "Toilet": return String(localized: "Toilet")
        case "Bathtub": return String(localized: "Bathtub")
        case "Oven": return String(localized: "Oven")
        case "Dishwasher": return String(localized: "Dishwasher")
        case "Table": return String(localized: "Table")
        case "Sofa": return String(localized: "Sofa")
        case "Chair": return String(localized: "Chair")
        case "Fireplace": return String(localized: "Fireplace")
        case "Television": return String(localized: "Television")
        case "Stairs": return String(localized: "Stairs")
        default: return name
        }
    }
}
