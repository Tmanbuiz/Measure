import Foundation

/// "Will it get through?": can a box-shaped item be carried through a doorway, and turned into it from a hallway?
///
/// Every way of carrying the item is tried: which side goes through first, which side points up, and tilted up to
/// 45° in the doorway (how a mattress goes through diagonally). The hallway turn uses the classic result for moving
/// a rectangle of width w around a right-angled corner between passages of widths a and b: it fits if its length is
/// at most the minimum over θ of a / sin θ + b / cos θ − w (tan θ + cot θ).
public enum PassageCheck {
    /// Which side of the item goes through first, and which side points up.
    public enum Way: String, CaseIterable, Codable {
        /// Width along the way, height up: a sofa carried upright, arm first.
        case uprightEndFirst
        /// Width along the way, depth up: a sofa on its back, arm first.
        case onBackEndFirst
        /// Depth along the way, height up: a fridge walked in upright, front first.
        case uprightFrontFirst
        /// Depth along the way, width up: stood on one end, front first.
        case onEndFrontFirst
        /// Height along the way, depth up: lying on its back, top first.
        case onBackTopFirst
        /// Height along the way, width up: stood on one end, top first.
        case onEndTopFirst

        /// True when the item stays the right way up.
        public var isUpright: Bool { self == .uprightEndFirst || self == .uprightFrontFirst }

        /// (along the way, across the doorway, up), from the item's (width, depth, height).
        func sizes(width: Double, depth: Double, height: Double) -> (along: Double, across: Double, up: Double) {
            switch self {
            case .uprightEndFirst: return (width, depth, height)
            case .onBackEndFirst: return (width, height, depth)
            case .uprightFrontFirst: return (depth, width, height)
            case .onEndFrontFirst: return (depth, height, width)
            case .onBackTopFirst: return (height, width, depth)
            case .onEndTopFirst: return (height, depth, width)
            }
        }
    }

    public struct Option: Equatable {
        public let way: Way
        /// Degrees the item is turned in the doorway; 0 is square.
        public let tilt: Double
        /// Smallest gap left at the sides or top of the doorway, in metres. Negative means it's that much too big.
        public let clearance: Double
        /// Whether it can be turned into the doorway from the hallway; nil when no hallway was given.
        public let turnsFromHallway: Bool?

        /// Goes through the doorway (and around the turn, when there is one).
        public var fits: Bool { clearance >= 0 && turnsFromHallway != false }
    }

    public struct Result: Equatable {
        /// Every way of carrying it, best first.
        public let options: [Option]

        /// The way to carry it: one that fits, preferring the right way up when that leaves at least 2 cm.
        public var best: Option? { options.first }
        public var fits: Bool { best?.fits == true }
        /// It fits through the doorway itself, but no way of carrying it makes the turn from the hallway.
        public var blockedByTurn: Bool {
            !fits && options.contains { $0.clearance >= 0 && $0.turnsFromHallway == false }
        }
    }

    /// - Parameters:
    ///   - width, depth, height: the item, in metres (side to side, front to back, floor to top).
    ///   - doorWidth, doorHeight: the clear opening, in metres.
    ///   - hallwayWidth: the hallway the item arrives along, when it has to turn into the doorway.
    public static func check(width: Double, depth: Double, height: Double,
                             doorWidth: Double, doorHeight: Double, hallwayWidth: Double? = nil) -> Result {
        let options = Way.allCases.map { way -> Option in
            let size = way.sizes(width: width, depth: depth, height: height)
            let fit = doorwayFit(across: size.across, up: size.up, doorWidth: doorWidth, doorHeight: doorHeight)
            var turns: Bool?
            if let hallwayWidth {
                let radians = fit.tilt * .pi / 180
                let footprint = size.across * cos(radians) + size.up * sin(radians)
                turns = canTurn(length: size.along, width: footprint, hallway: hallwayWidth, doorway: doorWidth)
            }
            return Option(way: way, tilt: fit.tilt, clearance: fit.clearance, turnsFromHallway: turns)
        }
        return Result(options: options.sorted(by: isBetter))
    }

    /// The tilt (0–45°) that leaves the most room in the doorway, and how much room that is.
    static func doorwayFit(across: Double, up: Double, doorWidth: Double, doorHeight: Double)
        -> (tilt: Double, clearance: Double) {
        var best = (tilt: 0.0, clearance: -Double.infinity)
        for step in 0...90 {
            let degrees = Double(step) * 0.5
            let radians = degrees * .pi / 180
            let wide = across * cos(radians) + up * sin(radians)
            let high = across * sin(radians) + up * cos(radians)
            let clearance = min(doorWidth - wide, doorHeight - high)
            if clearance > best.clearance + 1e-9 { best = (degrees, clearance) }
        }
        return best
    }

    /// Can an item `length` long and `width` wide (seen from above) get from the hallway into the doorway?
    static func canTurn(length: Double, width: Double, hallway: Double, doorway: Double) -> Bool {
        guard width <= hallway, width <= doorway else { return false }
        // Short enough to line up across the hallway, facing the doorway: no turn needed.
        if length <= hallway { return true }
        return length <= longestAroundCorner(width: width, passageA: hallway, passageB: doorway)
    }

    /// The longest item of the given width that can be turned between two passages at a right angle.
    public static func longestAroundCorner(width: Double, passageA: Double, passageB: Double) -> Double {
        var shortest = Double.infinity
        for step in 1..<900 {
            let angle = Double(step) * 0.1 * .pi / 180
            let length = passageA / sin(angle) + passageB / cos(angle) - width * (tan(angle) + 1 / tan(angle))
            shortest = min(shortest, length)
        }
        return shortest
    }

    /// Fits before doesn't; then the right way up when it leaves 2 cm; then square before tilted; then more room.
    private static func isBetter(_ a: Option, _ b: Option) -> Bool {
        if a.fits != b.fits { return a.fits }
        if a.fits {
            let aUpright = a.way.isUpright && a.clearance >= 0.02
            let bUpright = b.way.isUpright && b.clearance >= 0.02
            if aUpright != bUpright { return aUpright }
            let aSquare = a.tilt == 0
            let bSquare = b.tilt == 0
            if aSquare != bSquare { return aSquare }
        }
        return a.clearance > b.clearance
    }
}
