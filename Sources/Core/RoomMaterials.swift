import Foundation

/// Paint, flooring and baseboard for a scanned room. Estimates to shop with, not exact quantities.
public struct RoomMaterials: Equatable {
    public struct Options: Equatable {
        /// Coats of paint.
        public var coats: Int
        /// Square metres one litre covers per coat. Most paint labels say about 37 m² (400 ft²) per 3.78 L gallon.
        public var coveragePerLitre: Double
        /// Litres in one can: 3.78 for a gallon can.
        public var canLitres: Double
        /// Paint the ceiling too.
        public var includeCeiling: Bool
        /// Extra flooring for cuts and mistakes: 0.10 is 10%.
        public var flooringWaste: Double
        /// Square metres of flooring in one box, when known.
        public var boxCoverage: Double?
        /// Length of one piece of baseboard: 2.44 m is 8 ft.
        public var baseboardPiece: Double

        public init(coats: Int = 2, coveragePerLitre: Double = 37.16 / 3.785, canLitres: Double = 3.78,
                    includeCeiling: Bool = false, flooringWaste: Double = 0.10, boxCoverage: Double? = nil,
                    baseboardPiece: Double = 2.4384) {
            self.coats = coats
            self.coveragePerLitre = coveragePerLitre
            self.canLitres = canLitres
            self.includeCeiling = includeCeiling
            self.flooringWaste = flooringWaste
            self.boxCoverage = boxCoverage
            self.baseboardPiece = baseboardPiece
        }
    }

    /// Walls, top to bottom, with doors, windows and openings taken out (m²).
    public let wallArea: Double
    /// The doors, windows and openings taken out (m²).
    public let openingArea: Double
    /// Floor area (m²); the ceiling is the same.
    public let floorArea: Double
    /// False when the floor area is the box around the walls because the scan found no floor.
    public let floorIsFromScan: Bool
    /// Area painted: the walls, plus the ceiling when chosen (m²).
    public let paintArea: Double
    public let paintLitres: Double
    public let paintCans: Int
    /// Floor area plus the extra for waste (m²).
    public let flooringArea: Double
    public let flooringBoxes: Int?
    /// Around the walls, less doorways and openings, plus 10% for cuts (m).
    public let baseboardLength: Double
    public let baseboardPieces: Int

    public static func estimate(_ plan: FloorPlan, options: Options = Options()) -> RoomMaterials {
        let gross = plan.walls.reduce(0) { $0 + $1.length * max($1.height, 0) }
        let gaps = plan.openingsAndFixtures.reduce(0) { $0 + $1.length * max($1.height, 0) }
        let walls = max(gross - gaps, 0)
        let floor = plan.areaEstimate
        let floorArea = floor?.value ?? 0
        let paintArea = walls + (options.includeCeiling ? floorArea : 0)
        let litres = paintArea * Double(max(options.coats, 1)) / max(options.coveragePerLitre, 0.1)
        let flooring = floorArea * (1 + max(options.flooringWaste, 0))
        let boxes = options.boxCoverage.flatMap { $0 > 0 ? roundUp(flooring / $0) : nil }
        // Doorways and openings that reach the floor have no baseboard.
        let gapsAtFloor = plan.openingsAndFixtures
            .filter { $0.kind != .window && ($0.bottom ?? 0) < 0.1 }
            .reduce(0) { $0 + $1.length }
        let baseboard = max(plan.totalWallLength - gapsAtFloor, 0) * 1.10
        return RoomMaterials(wallArea: walls, openingArea: min(gaps, gross), floorArea: floorArea,
                             floorIsFromScan: plan.floorArea.map { $0 > 0 } ?? false,
                             paintArea: paintArea, paintLitres: litres,
                             paintCans: roundUp(litres / max(options.canLitres, 0.1)),
                             flooringArea: flooring, flooringBoxes: boxes,
                             baseboardLength: baseboard,
                             baseboardPieces: roundUp(baseboard / max(options.baseboardPiece, 0.1)))
    }

    /// Whole units to buy, ignoring rounding dust such as 2.0000001.
    static func roundUp(_ value: Double) -> Int {
        guard value.isFinite, value > 1e-6 else { return 0 }
        return Int((value - 1e-6).rounded(.up))
    }
}
