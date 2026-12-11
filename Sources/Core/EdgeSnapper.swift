import Foundation

/// A small greyscale square cut from the camera image, centred on the crosshair.
public struct LumaPatch {
    public let width: Int
    public let height: Int
    /// Brightness 0–255, row by row from the top.
    public let pixels: [UInt8]

    public init?(width: Int, height: Int, pixels: [UInt8]) {
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    @inline(__always) func value(_ x: Int, _ y: Int) -> Int {
        Int(pixels[y * width + x])
    }
}

public enum SnapKind: String, Codable {
    case none
    case edge
    case corner
}

/// Where the crosshair should jump to: onto a straight edge, or onto a corner where two edges meet.
public struct EdgeSnap: Equatable {
    /// Offset from the centre of the patch to the snapped point, in pixels.
    public let dx: Int
    public let dy: Int
    /// True when a line running along the patch's columns (constant x) was found.
    public let snapsX: Bool
    /// True when a line running along the patch's rows (constant y) was found.
    public let snapsY: Bool

    public var kind: SnapKind {
        if snapsX && snapsY { return .corner }
        return snapsX || snapsY ? .edge : .none
    }
}

/// Finds the edges of window frames, door frames, shelves and the like near the crosshair, so a
/// point lands exactly on the edge instead of wherever the hand happened to be.
///
/// It looks for a straight line of strong brightness change running along the image's rows or
/// columns. Each half of the patch is checked separately, so the corner of a frame (where a line
/// stops halfway) still counts. Busy textures such as wood grain or patterned fabric produce many
/// similar lines, so a line must clearly stand out before it is used.
public enum EdgeSnapper {
    /// - Parameters:
    ///   - radius: How far from the centre to look, in pixels.
    ///   - minContrast: Smallest brightness change (0–255) that counts as part of an edge.
    ///   - dominance: How many times stronger than a typical line the winner must be.
    ///   - coverage: Share of a half-line that must show the brightness change.
    public static func find(in patch: LumaPatch, radius: Int, minContrast: Double = 16,
                            dominance: Double = 2.5, coverage: Double = 0.7) -> EdgeSnap? {
        let cx = patch.width / 2
        let cy = patch.height / 2
        guard radius >= 3,
              cx - radius - 1 >= 0, cx + radius + 1 <= patch.width - 1,
              cy - radius - 1 >= 0, cy + radius + 1 <= patch.height - 1 else { return nil }
        let column = bestLine(patch, alongColumns: true, cx: cx, cy: cy, radius: radius,
                              minContrast: minContrast, dominance: dominance, coverage: coverage)
        let row = bestLine(patch, alongColumns: false, cx: cx, cy: cy, radius: radius,
                           minContrast: minContrast, dominance: dominance, coverage: coverage)
        guard column != nil || row != nil else { return nil }
        return EdgeSnap(dx: column ?? 0, dy: row ?? 0, snapsX: column != nil, snapsY: row != nil)
    }

    /// The offset of the strongest qualifying line from the centre, or nil when none stands out.
    static func bestLine(_ patch: LumaPatch, alongColumns: Bool, cx: Int, cy: Int, radius: Int,
                         minContrast: Double, dominance: Double, coverage: Double) -> Int? {
        var scores: [Double] = []
        scores.reserveCapacity(radius * 2 + 1)
        var best: (offset: Int, score: Double)?
        for offset in -radius...radius {
            var lineScore = 0.0
            var qualifies = false
            for half in 0..<2 {
                let steps: ClosedRange<Int> = half == 0 ? (-radius)...0 : 0...radius
                var sum = 0.0
                var strong = 0
                for step in steps {
                    let change: Int
                    if alongColumns {
                        let x = cx + offset
                        let y = cy + step
                        change = abs(patch.value(x + 1, y) - patch.value(x - 1, y))
                    } else {
                        let x = cx + step
                        let y = cy + offset
                        change = abs(patch.value(x, y + 1) - patch.value(x, y - 1))
                    }
                    sum += Double(change)
                    if Double(change) >= minContrast { strong += 1 }
                }
                let average = sum / Double(steps.count)
                lineScore = max(lineScore, average)
                if average >= minContrast, Double(strong) / Double(steps.count) >= coverage {
                    qualifies = true
                }
            }
            scores.append(lineScore)
            guard qualifies else { continue }
            if let current = best {
                if lineScore > current.score || (lineScore == current.score && abs(offset) < abs(current.offset)) {
                    best = (offset, lineScore)
                }
            } else {
                best = (offset, lineScore)
            }
        }
        guard let winner = best else { return nil }
        let typical = max(median(scores), 2.0)
        return winner.score >= dominance * typical ? winner.offset : nil
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        return sorted[sorted.count / 2]
    }
}

/// The average of repeated readings of the same thing, and how far apart they were.
public struct RepeatSummary: Equatable {
    public let count: Int
    public let mean: Double
    /// Half the gap between the highest and lowest reading: the "±" shown next to the average.
    public let plusMinus: Double

    public init?(_ values: [Double]) {
        guard let low = values.min(), let high = values.max() else { return nil }
        count = values.count
        mean = values.reduce(0, +) / Double(values.count)
        plusMinus = (high - low) / 2
    }
}
