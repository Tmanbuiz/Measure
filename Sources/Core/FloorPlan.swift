import Foundation

/// A wall, door, window or opening seen from above, in metres.
public struct PlanSegment: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable, CaseIterable {
        case wall
        case door
        case window
        case opening

        public var title: String {
            switch self {
            case .wall: return "Wall"
            case .door: return "Door"
            case .window: return "Window"
            case .opening: return "Opening"
            }
        }
    }

    public var id: UUID
    public var start: Vec2
    public var end: Vec2
    public var kind: Kind
    /// How tall the wall, door or window is.
    public var height: Double
    /// Height of the bottom edge above the floor, for doors, windows and openings. Nil for walls and older scans.
    public var bottom: Double?

    public init(id: UUID = UUID(), start: Vec2, end: Vec2, kind: Kind, height: Double, bottom: Double? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.kind = kind
        self.height = height
        self.bottom = bottom
    }

    /// Height of the top edge above the floor, when the bottom is known.
    public var top: Double? { bottom.map { $0 + height } }

    public var length: Double { start.distance(to: end) }
    public var midpoint: Vec2 { (start + end) / 2 }
    public var direction: Vec2 { (end - start).normalized }
}

/// A piece of furniture or fixture seen from above.
public struct PlanObject: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var center: Vec2
    /// Width along the object's own x axis, and depth.
    public var size: Vec2
    /// Turn from the plan's x axis, in radians.
    public var rotation: Double

    public init(id: UUID = UUID(), name: String, center: Vec2, size: Vec2, rotation: Double) {
        self.id = id
        self.name = name
        self.center = center
        self.size = size
        self.rotation = rotation
    }

    public var corners: [Vec2] {
        let ax = Vec2(cos(rotation), sin(rotation))
        let ay = ax.perpendicular
        let hx = size.x / 2
        let hy = size.y / 2
        return [
            center + ax * hx + ay * hy,
            center - ax * hx + ay * hy,
            center - ax * hx - ay * hy,
            center + ax * hx - ay * hy
        ]
    }
}

public struct PlanBounds: Equatable {
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }
}

public struct FloorPlan: Codable, Equatable {
    public var segments: [PlanSegment]
    public var objects: [PlanObject]
    /// Floor area from the scan, in square metres, when the floor was found.
    public var floorArea: Double?
    /// Average wall height.
    public var ceilingHeight: Double?

    public init(segments: [PlanSegment], objects: [PlanObject] = [], floorArea: Double? = nil, ceilingHeight: Double? = nil) {
        self.segments = segments
        self.objects = objects
        self.floorArea = floorArea
        self.ceilingHeight = ceilingHeight
    }

    public var walls: [PlanSegment] { segments.filter { $0.kind == .wall } }
    public var windows: [PlanSegment] { segments.filter { $0.kind == .window } }
    public var openingsAndFixtures: [PlanSegment] { segments.filter { $0.kind != .wall } }
    public var totalWallLength: Double { walls.reduce(0) { $0 + $1.length } }

    public var bounds: PlanBounds? {
        let points = segments.flatMap { [$0.start, $0.end] } + objects.flatMap { $0.corners }
        guard let first = points.first else { return nil }
        var box = PlanBounds(minX: first.x, minY: first.y, maxX: first.x, maxY: first.y)
        for p in points {
            box.minX = min(box.minX, p.x)
            box.minY = min(box.minY, p.y)
            box.maxX = max(box.maxX, p.x)
            box.maxY = max(box.maxY, p.y)
        }
        return box
    }

    /// The scanned floor area, or the size of the box around the walls when the floor wasn't found.
    public var areaEstimate: (value: Double, isExact: Bool)? {
        if let floorArea, floorArea > 0 { return (floorArea, false) } // RoomPlan estimates are not exact
        guard let box = bounds, box.width > 0, box.height > 0 else { return nil }
        return (box.width * box.height, false)
    }
}

public enum PlanBuilder {
    /// A plan segment from its centre, the direction along its length, and its length.
    public static func segment(center: Vec2, direction: Vec2, length: Double, kind: PlanSegment.Kind,
                               height: Double, bottom: Double? = nil, id: UUID = UUID()) -> PlanSegment {
        let unit = direction.normalized
        let half = unit * (length / 2)
        return PlanSegment(id: id, start: center - half, end: center + half, kind: kind, height: height, bottom: bottom)
    }
}

/// Fits a plan inside a drawing area, keeping its shape.
public struct PlanLayout {
    public let scale: Double
    public let offsetX: Double
    public let offsetY: Double

    public init(plan: FloorPlan, width: Double, height: Double, padding: Double) {
        guard let box = plan.bounds, width > padding * 2, height > padding * 2 else {
            scale = 1
            offsetX = width / 2
            offsetY = height / 2
            return
        }
        let planWidth = max(box.width, 0.01)
        let planHeight = max(box.height, 0.01)
        let usableWidth = width - padding * 2
        let usableHeight = height - padding * 2
        scale = min(usableWidth / planWidth, usableHeight / planHeight)
        offsetX = padding + (usableWidth - planWidth * scale) / 2 - box.minX * scale
        offsetY = padding + (usableHeight - planHeight * scale) / 2 - box.minY * scale
    }

    public func map(_ point: Vec2) -> Vec2 {
        Vec2(point.x * scale + offsetX, point.y * scale + offsetY)
    }
}
