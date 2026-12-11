import Foundation

/// Combines the last few readings of the spot under the crosshair, dropping outliers, so a placed
/// point is steadier and more accurate than any single camera frame.
public struct PointStabilizer {
    public private(set) var samples: [Vec3] = []
    public let capacity: Int
    /// A reading further than this from the current average means the crosshair moved to a new spot.
    public let jumpDistance: Double

    public init(capacity: Int = 10, jumpDistance: Double = 0.03) {
        self.capacity = max(1, capacity)
        self.jumpDistance = jumpDistance
    }

    public mutating func add(_ point: Vec3) {
        if let current = stablePoint(), current.distance(to: point) > jumpDistance {
            samples.removeAll()
        }
        samples.append(point)
        if samples.count > capacity {
            samples.removeFirst(samples.count - capacity)
        }
    }

    public mutating func reset() {
        samples.removeAll()
    }

    /// Average of the readings that sit within `tolerance` metres of the median reading.
    public func stablePoint(tolerance: Double = 0.01) -> Vec3? {
        guard !samples.isEmpty else { return nil }
        let middle = Vec3(
            PointStabilizer.median(samples.map { $0.x }),
            PointStabilizer.median(samples.map { $0.y }),
            PointStabilizer.median(samples.map { $0.z })
        )
        let close = samples.filter { $0.distance(to: middle) <= tolerance }
        guard !close.isEmpty else { return middle }
        return close.reduce(Vec3.zero, +) / Double(close.count)
    }

    /// Largest distance of a reading from the average: how much the reading is jumping around.
    public var spread: Double {
        guard let centre = stablePoint(tolerance: .infinity) else { return 0 }
        return samples.map { $0.distance(to: centre) }.max() ?? 0
    }

    /// True once there are enough close readings to trust the point.
    public func isSteady(minimumSamples: Int = 5, maximumSpread: Double = 0.006) -> Bool {
        samples.count >= minimumSamples && spread <= maximumSpread
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }
}
