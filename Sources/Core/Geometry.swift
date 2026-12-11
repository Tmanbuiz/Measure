import Foundation

public enum Geometry {
    /// Area of a flat (or nearly flat) polygon in 3D, in square metres. Works for any orientation
    /// (floor, wall or tilted), using Newell's method.
    public static func polygonArea(_ points: [Vec3]) -> Double {
        guard points.count >= 3 else { return 0 }
        var normal = Vec3.zero
        for index in points.indices {
            let a = points[index]
            let b = points[(index + 1) % points.count]
            normal.x += (a.y - b.y) * (a.z + b.z)
            normal.y += (a.z - b.z) * (a.x + b.x)
            normal.z += (a.x - b.x) * (a.y + b.y)
        }
        return normal.length / 2
    }

    /// Area of a polygon on a flat plan, in square metres.
    public static func polygonArea(_ points: [Vec2]) -> Double {
        guard points.count >= 3 else { return 0 }
        var sum = 0.0
        for index in points.indices {
            let a = points[index]
            let b = points[(index + 1) % points.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// Total length along the points, in order.
    public static func pathLength(_ points: [Vec3]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total = 0.0
        for index in 1..<points.count {
            total += points[index - 1].distance(to: points[index])
        }
        return total
    }

    /// Length around a closed shape.
    public static func perimeter(_ points: [Vec3]) -> Double {
        guard points.count >= 2 else { return 0 }
        guard let first = points.first, let last = points.last else { return 0 }
        return pathLength(points) + (points.count >= 3 ? last.distance(to: first) : 0)
    }

    /// Average of the points.
    public static func centroid(_ points: [Vec3]) -> Vec3 {
        guard !points.isEmpty else { return .zero }
        return points.reduce(Vec3.zero, +) / Double(points.count)
    }
}

/// The extra readings for one measured line, like the details a tape measure app shows.
public struct SegmentInfo: Equatable {
    /// Straight-line distance between the two points.
    public let length: Double
    /// Distance across the floor, ignoring the height difference.
    public let horizontal: Double
    /// Height difference. Positive when the second point is higher.
    public let vertical: Double
    /// 0° is perfectly level, 90° is straight up and down.
    public let angleFromLevel: Double

    public init(from a: Vec3, to b: Vec3) {
        let delta = b - a
        length = delta.length
        horizontal = (delta.x * delta.x + delta.z * delta.z).squareRoot()
        vertical = delta.y
        angleFromLevel = length > 0 ? atan2(abs(delta.y), horizontal) * 180 / .pi : 0
    }

    /// Within 1° of level.
    public var isLevel: Bool { length > 0 && angleFromLevel <= 1 }
    /// Within 1° of straight up and down.
    public var isPlumb: Bool { length > 0 && angleFromLevel >= 89 }
}
