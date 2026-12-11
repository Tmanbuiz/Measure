import XCTest
@testable import MeasureCore

final class PointStabilizerTests: XCTestCase {
    func testIgnoresAnOutlier() throws {
        var stabilizer = PointStabilizer(capacity: 10)
        let jitter: [Double] = [0.002, -0.001, 0.0015, -0.002, 0.001, 0, -0.0015, 0.002, -0.001]
        for offset in jitter {
            stabilizer.add(Vec3(1 + offset, 1 - offset, 1))
        }
        stabilizer.add(Vec3(1.02, 1, 1)) // a bad reading 2 cm off
        let point = try XCTUnwrap(stabilizer.stablePoint())
        XCTAssertEqual(point.distance(to: Vec3(1, 1, 1)), 0, accuracy: 0.0015)
    }

    func testMovingToANewSpotStartsOver() throws {
        var stabilizer = PointStabilizer()
        for _ in 0..<5 { stabilizer.add(Vec3(0, 0, 0)) }
        stabilizer.add(Vec3(0.5, 0, 0))
        XCTAssertEqual(stabilizer.samples.count, 1)
        XCTAssertEqual(try XCTUnwrap(stabilizer.stablePoint()), Vec3(0.5, 0, 0))
    }

    func testSteadyAfterEnoughCloseReadings() {
        var stabilizer = PointStabilizer()
        for i in 0..<4 { stabilizer.add(Vec3(0.001 * Double(i % 2), 0, 0)) }
        XCTAssertFalse(stabilizer.isSteady(), "Needs five readings")
        stabilizer.add(Vec3(0, 0, 0))
        XCTAssertTrue(stabilizer.isSteady())
    }

    func testKeepsOnlyTheNewestReadings() {
        var stabilizer = PointStabilizer(capacity: 3)
        for i in 0..<6 { stabilizer.add(Vec3(0.001 * Double(i), 0, 0)) }
        XCTAssertEqual(stabilizer.samples.count, 3)
        XCTAssertEqual(stabilizer.samples.first?.x ?? 0, 0.003, accuracy: 1e-12)
    }
}
