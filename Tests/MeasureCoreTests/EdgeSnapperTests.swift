import XCTest
@testable import MeasureCore

final class EdgeSnapperTests: XCTestCase {
    let size = 99
    let radius = 48

    func patch(_ brightness: (Int, Int) -> Int) -> LumaPatch {
        var pixels: [UInt8] = []
        pixels.reserveCapacity(size * size)
        for y in 0..<size {
            for x in 0..<size {
                pixels.append(UInt8(clamping: brightness(x, y)))
            }
        }
        return LumaPatch(width: size, height: size, pixels: pixels)!
    }

    func testSnapsToAVerticalEdge() throws {
        // A frame edge 10 pixels left of the crosshair.
        let snap = try XCTUnwrap(EdgeSnapper.find(in: patch { x, _ in x >= 39 ? 180 : 60 }, radius: radius))
        XCTAssertEqual(snap.dx, -10)
        XCTAssertTrue(snap.snapsX)
        XCTAssertFalse(snap.snapsY)
        XCTAssertEqual(snap.kind, .edge)
    }

    func testSnapsToAHorizontalEdge() throws {
        let snap = try XCTUnwrap(EdgeSnapper.find(in: patch { _, y in y >= 56 ? 200 : 40 }, radius: radius))
        XCTAssertTrue([6, 7].contains(snap.dy))
        XCTAssertFalse(snap.snapsX)
        XCTAssertEqual(snap.kind, .edge)
    }

    func testSnapsToACorner() throws {
        // The top-left corner of a bright frame, up and to the right of the crosshair.
        let snap = try XCTUnwrap(EdgeSnapper.find(in: patch { x, y in x >= 54 && y >= 41 ? 210 : 50 }, radius: radius))
        XCTAssertEqual(snap.kind, .corner)
        XCTAssertTrue([4, 5].contains(snap.dx))
        XCTAssertTrue([-9, -8].contains(snap.dy))
    }

    func testSoftEdgeOnANoisyWall() throws {
        var seed: UInt32 = 3
        let snap = try XCTUnwrap(EdgeSnapper.find(in: patch { x, _ in
            seed = seed &* 1_103_515_245 &+ 12_345
            let noise = Int(seed >> 16) % 9 - 4
            let base = x < 59 ? 60 : (x == 59 ? 120 : (x == 60 ? 150 : 180))
            return base + noise
        }, radius: radius))
        XCTAssertTrue((9...11).contains(snap.dx))
        XCTAssertEqual(snap.kind, .edge)
    }

    func testPlainWallDoesNotSnap() {
        var seed: UInt32 = 7
        let wall = patch { _, _ in
            seed = seed &* 1_103_515_245 &+ 12_345
            return 128 + Int(seed >> 16) % 7 - 3
        }
        XCTAssertNil(EdgeSnapper.find(in: wall, radius: radius))
    }

    func testBusyTextureDoesNotSnap() {
        // Stripes every 3 pixels: lots of edges, none stands out.
        XCTAssertNil(EdgeSnapper.find(in: patch { x, _ in (x / 3) % 2 == 1 ? 180 : 60 }, radius: radius))
    }

    func testSlantedEdgeDoesNotSnap() {
        XCTAssertNil(EdgeSnapper.find(in: patch { x, y in x > y ? 180 : 60 }, radius: radius))
    }

    func testRadiusMustFitInThePatch() {
        XCTAssertNil(EdgeSnapper.find(in: patch { x, _ in x >= 39 ? 180 : 60 }, radius: 49))
    }

    func testPatchSizeIsChecked() {
        XCTAssertNil(LumaPatch(width: 3, height: 3, pixels: [0, 0]))
    }
}

final class RepeatSummaryTests: XCTestCase {
    func testAverageAndSpread() throws {
        let summary = try XCTUnwrap(RepeatSummary([1.96, 1.962, 1.958]))
        XCTAssertEqual(summary.count, 3)
        XCTAssertEqual(summary.mean, 1.96, accuracy: 1e-9)
        XCTAssertEqual(summary.plusMinus, 0.002, accuracy: 1e-9)
    }

    func testEmpty() {
        XCTAssertNil(RepeatSummary([]))
    }
}
