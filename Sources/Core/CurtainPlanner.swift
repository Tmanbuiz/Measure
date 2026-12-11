import Foundation

/// Where the bottom of the curtain should end.
public enum CurtainStyle: String, Codable, CaseIterable, Identifiable {
    case floor
    case belowSill
    case sill

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .floor: return "Floor length"
        case .belowSill: return "Below the sill"
        case .sill: return "Sill length"
        }
    }

    public var needsSillHeight: Bool { self != .floor }
}

/// How the curtain hangs from the rod. This changes where the bottom ends up.
public enum CurtainHeading: String, Codable, CaseIterable, Identifiable {
    case grommet
    case rodPocket
    case rings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .grommet: return "Grommets"
        case .rodPocket: return "Rod pocket"
        case .rings: return "Rings or clips"
        }
    }

    /// How much higher the bottom of the curtain sits than it would if the top edge of the fabric were
    /// level with the top of the rod. Grommets and rod pockets let fabric rise above the rod, so the
    /// curtain hangs a little shorter than its listed length; rings and clips hang it lower.
    public var hemRaise: Double {
        switch self {
        case .grommet: return LengthFormat.metres(fromInches: 1.25)
        case .rodPocket: return LengthFormat.metres(fromInches: 1.5)
        case .rings: return -LengthFormat.metres(fromInches: 1.75)
        }
    }
}

/// What was measured at the window. All values are metres, heights are from the floor.
public struct WindowMeasurements: Codable, Equatable {
    /// Outside edge to outside edge of the window frame or trim.
    public var frameWidth: Double
    /// Floor to the top of the frame or trim.
    public var frameTopHeight: Double
    /// Floor to the bottom of the frame (the sill).
    public var sillHeight: Double?
    /// Floor to ceiling.
    public var ceilingHeight: Double?
    /// Floor to the top of an electric baseboard heater under the window, if there is one.
    public var heaterTopHeight: Double?

    public init(frameWidth: Double, frameTopHeight: Double, sillHeight: Double? = nil,
                ceilingHeight: Double? = nil, heaterTopHeight: Double? = nil) {
        self.frameWidth = frameWidth
        self.frameTopHeight = frameTopHeight
        self.sillHeight = sillHeight
        self.ceilingHeight = ceilingHeight
        self.heaterTopHeight = heaterTopHeight
    }
}

public struct CurtainPreferences: Codable, Equatable {
    public var style: CurtainStyle
    public var heading: CurtainHeading
    /// How far the top of the rod sits above the top of the frame.
    public var rodGapAboveFrame: Double
    /// How far the rod reaches past each side of the frame.
    public var rodExtensionPerSide: Double
    /// Total width of all panels divided by the window width. 2 is the usual full look.
    public var fullness: Double

    public init(style: CurtainStyle = .floor, heading: CurtainHeading = .grommet, rodGapAboveFrame: Double = 0.10,
                rodExtensionPerSide: Double = 0.15, fullness: Double = 2.0) {
        self.style = style
        self.heading = heading
        self.rodGapAboveFrame = rodGapAboveFrame
        self.rodExtensionPerSide = rodExtensionPerSide
        self.fullness = fullness
    }
}

public enum LengthFit: String, Codable {
    case best
    case good
    case tooShort
    case tooLong
}

/// One curtain length and where it would end.
public struct LengthOption: Equatable, Identifiable {
    /// Listed length of one panel, in inches.
    public let inches: Double
    /// Where the top of the rod must be for the bottom of the curtain to land where you want it.
    public let rodTopForTarget: Double
    /// That rod height, kept between the top of the frame and the highest sensible spot.
    public let rodTop: Double
    /// Height of the bottom of the curtain above the floor with the rod at `rodTop`.
    /// Negative means the curtain would lie on the floor by that much.
    public let hemHeight: Double
    public let fit: LengthFit

    public var id: Double { inches }
    public var lengthMetres: Double { LengthFormat.metres(fromInches: inches) }
}

/// One panel width and how many panels it takes.
public struct WidthOption: Equatable, Identifiable {
    public let panelWidthInches: Double
    public let panels: Int
    /// Packs of two panels.
    public let packs: Int
    /// Total panel width divided by the window width.
    public let fullness: Double
    /// True when the panels are wide enough to close across the whole rod.
    public let closesAcrossRod: Bool

    public var id: Double { panelWidthInches }
}

public struct BlindSize: Equatable {
    public let width: Double
    public let height: Double?
}

public enum CurtainWarning: Equatable {
    /// Below-the-sill and sill-length curtains need the sill height.
    case needsSillHeight
    /// An electric baseboard heater is under the window, so the bottom was raised to this height.
    case heaterRaisedHem(to: Double)
    /// The ceiling keeps the rod lower than planned; this is the highest rod top that fits.
    case rodLimitedByCeiling(maxRodTop: Double)
    /// There is no room for a rod above the frame.
    case noRoomAboveFrame
}

public struct CurtainPlan: Equatable {
    public let rodLength: Double
    /// An adjustable rod size that covers `rodLength`, in inches, such as 66...120.
    public let rodRangeInches: ClosedRange<Int>?
    public let needsCenterSupport: Bool
    public let plannedRodTop: Double
    public let minRodTop: Double
    public let maxRodTop: Double
    /// Where the bottom of the curtain should end, above the floor.
    public let targetHem: Double
    /// The exact listed length that would land on target with the rod at `plannedRodTop`.
    public let idealLengthInches: Double
    public let lengths: [LengthOption]
    public let widths: [WidthOption]
    public let blindOutsideMount: BlindSize
    public let warnings: [CurtainWarning]

    public var bestLength: LengthOption? { lengths.first { $0.fit == .best } }
    public var bestWidth: WidthOption? { widths.first }
}

/// Sizes copied from a product listing, such as "42W x 84L inch (2 Panels)".
public struct ListingSize: Codable, Equatable {
    public var panelWidthInches: Double
    public var panelLengthInches: Double
    public var panelsPerPack: Int

    public init(panelWidthInches: Double, panelLengthInches: Double, panelsPerPack: Int = 2) {
        self.panelWidthInches = panelWidthInches
        self.panelLengthInches = panelLengthInches
        self.panelsPerPack = panelsPerPack
    }
}

public struct PackOption: Equatable, Identifiable {
    public let packs: Int
    public let panels: Int
    public let fullness: Double
    public let closesAcrossRod: Bool
    public var id: Int { packs }
}

public struct ListingCheck: Equatable {
    /// Packs needed to reach the chosen fullness.
    public let packsNeeded: Int
    public let panelsNeeded: Int
    public let packOptions: [PackOption]
    public let length: LengthOption
}

public enum CurtainPlanner {
    public static let standardLengthsInches: [Double] = [45, 54, 63, 72, 84, 90, 95, 96, 102, 108, 120]
    public static let standardWidthsInches: [Double] = [42, 50, 52, 54, 100]
    public static let rodRangesInches: [ClosedRange<Int>] = [28...48, 36...72, 48...84, 66...120, 72...144, 120...170]

    /// A floor-length curtain should end just above the floor.
    public static let floorClearance = 0.01
    /// Keep fabric at least this far above an electric baseboard heater.
    public static let heaterClearance = 0.30
    /// Without a ceiling height, the rod is kept within this distance above the frame.
    public static let maxRodAboveFrameWithoutCeiling = 0.30
    /// Leave this much space between the top of the rod and the ceiling.
    public static let ceilingGap = 0.04
    /// A curtain ending this much higher than planned still counts as a fit.
    public static let toleranceAbove = 0.04
    /// A curtain ending this much lower than planned (touching the floor) still counts as a fit.
    public static let toleranceBelow = 0.02
    /// Rods longer than this need a middle bracket so they don't sag.
    public static let centerSupportLength = 1.5

    public static func plan(_ window: WindowMeasurements, _ preferences: CurtainPreferences) -> CurtainPlan {
        var warnings: [CurtainWarning] = []
        let target = targetHem(window, preferences, warnings: &warnings)
        let limits = rodLimits(window, warnings: &warnings)

        let wanted = window.frameTopHeight + preferences.rodGapAboveFrame
        let plannedRodTop = min(max(wanted, limits.min), limits.max)
        if wanted > limits.max + 0.001, window.ceilingHeight != nil, !warnings.contains(.noRoomAboveFrame) {
            warnings.append(.rodLimitedByCeiling(maxRodTop: limits.max))
        }

        let rodLength = window.frameWidth + 2 * preferences.rodExtensionPerSide
        let rodInches = LengthFormat.inchesValue(rodLength)
        let range = rodRangesInches.first { Double($0.lowerBound) <= rodInches && rodInches <= Double($0.upperBound) - 2 }
            ?? rodRangesInches.first { Double($0.lowerBound) <= rodInches && rodInches <= Double($0.upperBound) }

        var lengths = standardLengthsInches.map {
            lengthOption(inches: $0, target: target, heading: preferences.heading, minRodTop: limits.min, maxRodTop: limits.max)
        }
        let fitting = lengths.indices.filter { lengths[$0].fit == .good }
        if let bestIndex = fitting.min(by: { abs(lengths[$0].rodTop - plannedRodTop) < abs(lengths[$1].rodTop - plannedRodTop) }) {
            let chosen = lengths[bestIndex]
            lengths[bestIndex] = LengthOption(inches: chosen.inches, rodTopForTarget: chosen.rodTopForTarget, rodTop: chosen.rodTop,
                                              hemHeight: chosen.hemHeight, fit: .best)
        }

        let ideal = LengthFormat.inchesValue(plannedRodTop - target + preferences.heading.hemRaise)
        let widths = widthOptions(window: window, preferences: preferences, rodLength: rodLength)

        var blindHeight: Double? = nil
        if let sill = window.sillHeight, window.frameTopHeight > sill {
            blindHeight = window.frameTopHeight - sill + 0.08
        }
        let blind = BlindSize(width: window.frameWidth + 0.08, height: blindHeight)

        return CurtainPlan(rodLength: rodLength, rodRangeInches: range, needsCenterSupport: rodLength > centerSupportLength,
                           plannedRodTop: plannedRodTop, minRodTop: limits.min, maxRodTop: limits.max, targetHem: target,
                           idealLengthInches: ideal, lengths: lengths, widths: widths, blindOutsideMount: blind, warnings: warnings)
    }

    /// Checks one product listing against the window: how many packs, and where the curtain ends.
    public static func check(_ listing: ListingSize, window: WindowMeasurements, preferences: CurtainPreferences) -> ListingCheck {
        var warnings: [CurtainWarning] = []
        let target = targetHem(window, preferences, warnings: &warnings)
        let limits = rodLimits(window, warnings: &warnings)
        let rodLength = window.frameWidth + 2 * preferences.rodExtensionPerSide
        let panelWidth = LengthFormat.metres(fromInches: max(listing.panelWidthInches, 1))
        let perPack = max(1, listing.panelsPerPack)

        let panelsNeeded = evenPanels(needed: window.frameWidth * preferences.fullness, panelWidth: panelWidth)
        let packsNeeded = Int((Double(panelsNeeded) / Double(perPack)).rounded(.up))

        // Always include the recommended number of packs, even when it exceeds four.
        let displayPacks = Array(1...min(4, max(1, packsNeeded))) + (packsNeeded > 4 ? [packsNeeded] : [])
        let options = displayPacks.map { packs -> PackOption in
            let panels = packs * perPack
            let total = Double(panels) * panelWidth
            return PackOption(packs: packs, panels: panels, fullness: total / max(window.frameWidth, 0.01),
                              closesAcrossRod: total >= rodLength * 1.2)
        }
        let length = lengthOption(inches: listing.panelLengthInches, target: target, heading: preferences.heading,
                                  minRodTop: limits.min, maxRodTop: limits.max)
        return ListingCheck(packsNeeded: packsNeeded, panelsNeeded: panelsNeeded, packOptions: options, length: length)
    }

    // MARK: - Parts

    static func targetHem(_ window: WindowMeasurements, _ preferences: CurtainPreferences, warnings: inout [CurtainWarning]) -> Double {
        var target = floorClearance
        switch preferences.style {
        case .floor:
            target = floorClearance
        case .belowSill:
            if let sill = window.sillHeight {
                target = max(floorClearance, sill - 0.15)
            } else {
                warnings.append(.needsSillHeight)
            }
        case .sill:
            if let sill = window.sillHeight {
                target = sill + 0.01
            } else {
                warnings.append(.needsSillHeight)
            }
        }
        if let heater = window.heaterTopHeight {
            let safe = heater + heaterClearance
            if target < safe {
                target = safe
                warnings.append(.heaterRaisedHem(to: safe))
            }
        }
        return target
    }

    static func rodLimits(_ window: WindowMeasurements, warnings: inout [CurtainWarning]) -> (min: Double, max: Double) {
        let lowest = window.frameTopHeight
        var highest = window.frameTopHeight + maxRodAboveFrameWithoutCeiling
        if let ceiling = window.ceilingHeight {
            highest = ceiling - ceilingGap
        }
        if highest < lowest {
            highest = lowest
            if !warnings.contains(.noRoomAboveFrame) {
                warnings.append(.noRoomAboveFrame)
            }
        }
        return (lowest, highest)
    }

    static func lengthOption(inches: Double, target: Double, heading: CurtainHeading, minRodTop: Double, maxRodTop: Double) -> LengthOption {
        let length = LengthFormat.metres(fromInches: inches)
        let rodForTarget = target + length - heading.hemRaise
        let rodTop = min(max(rodForTarget, minRodTop), maxRodTop)
        let hem = rodTop - length + heading.hemRaise
        let fit: LengthFit
        if hem > target + toleranceAbove {
            fit = .tooShort
        } else if hem < target - toleranceBelow {
            fit = .tooLong
        } else {
            fit = .good
        }
        return LengthOption(inches: inches, rodTopForTarget: rodForTarget, rodTop: rodTop, hemHeight: hem, fit: fit)
    }

    static func widthOptions(window: WindowMeasurements, preferences: CurtainPreferences, rodLength: Double) -> [WidthOption] {
        let needed = window.frameWidth * preferences.fullness
        let options = standardWidthsInches.map { inches -> WidthOption in
            let width = LengthFormat.metres(fromInches: inches)
            let panels = evenPanels(needed: needed, panelWidth: width)
            let total = Double(panels) * width
            return WidthOption(panelWidthInches: inches, panels: panels, packs: (panels + 1) / 2,
                               fullness: total / max(window.frameWidth, 0.01), closesAcrossRod: total >= rodLength * 1.2)
        }
        // Fewest panels first; between equal counts, the one closest to the chosen fullness.
        return options.sorted { a, b in
            if a.panels != b.panels { return a.panels < b.panels }
            return abs(a.fullness - preferences.fullness) < abs(b.fullness - preferences.fullness)
        }
    }

    /// An even number of panels (one or more per side) wide enough to add up to `needed`.
    static func evenPanels(needed: Double, panelWidth: Double) -> Int {
        guard panelWidth > 0 else { return 2 }
        var panels = Int((needed / panelWidth - 1e-6).rounded(.up))
        if panels % 2 == 1 { panels += 1 }
        return max(2, panels)
    }
}

extension ListingSize {
    /// Supports labelled mm/cm/inches. Unlabelled retailer sizes default to inches.
    /// Store everything as inches to preserve CurtainPlanner's calculation contract.
    public static func parse(_ text: String) -> ListingSize? {
        let pattern = #"([0-9]+(?:[.,][0-9]+)?)\s*(mm|cm|inches|inch|in|")?\s*(?:w(?:idth|ide)?)?\s*[x×X*]\s*([0-9]+(?:[.,][0-9]+)?)\s*(mm|cm|inches|inch|in|")?\s*(?:l(?:ength|ong)?)?\s*(mm|cm|inches|inch|in|")?"#
        guard let parts = firstMatch(pattern, in: text), parts.count == 5,
              let rawWidth = Double(parts[0].replacingOccurrences(of: ",", with: ".")),
              let rawLength = Double(parts[2].replacingOccurrences(of: ",", with: ".")) else { return nil }
        let widthUnit = parts[1].isEmpty ? (parts[3].isEmpty ? parts[4] : parts[3]) : parts[1]
        let lengthUnit = parts[3].isEmpty ? (parts[4].isEmpty ? parts[1] : parts[4]) : parts[3]
        func inches(_ value: Double, unit: String) -> Double {
            switch unit.lowercased() {
            case "mm": return value / 25.4
            case "cm": return value / 2.54
            default: return value
            }
        }
        let width = inches(rawWidth, unit: widthUnit)
        let length = inches(rawLength, unit: lengthUnit)
        guard width.isFinite, length.isFinite, width >= 1, length >= 1,
              width <= 240, length <= 240 else { return nil }
        let count = firstMatch(#"([0-9]+)\s*(?:-\s*)?(?:panels?|pcs|pieces)"#, in: text)?.first
        let panels = count.flatMap(Int.init) ?? 2
        guard (1...40).contains(panels) else { return nil }
        return ListingSize(panelWidthInches: width, panelLengthInches: length, panelsPerPack: panels)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            guard let capture = Range(match.range(at: index), in: text) else { return "" }
            return String(text[capture])
        }
    }
}
