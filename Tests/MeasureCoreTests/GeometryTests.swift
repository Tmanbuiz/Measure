import XCTest
@testable import MeasureCore

final class GeometryTests: XCTestCase {
    func testFloorRectangleArea() {
        let floor = [Vec3(0, 0, 0), Vec3(2, 0, 0), Vec3(2, 0, 3), Vec3(0, 0, 3)]
        XCTAssertEqual(Geometry.polygonArea(floor), 6, accuracy: 1e-9)
        XCTAssertEqual(Geometry.perimeter(floor), 10, accuracy: 1e-9)
    }

    func testWallRectangleArea() {
        let wall = [Vec3(0, 0, 0), Vec3(2, 0, 0), Vec3(2, 3, 0), Vec3(0, 3, 0)]
        XCTAssertEqual(Geometry.polygonArea(wall), 6, accuracy: 1e-9)
    }

    func testTiltedTriangleArea() {
        // Right triangle with legs 3 and 4 on a slope; area is 6 whatever the tilt.
        let tilt = Vec3(0, 0.6, 0.8)
        let triangle = [Vec3.zero, Vec3(3, 0, 0), tilt * 4]
        XCTAssertEqual(Geometry.polygonArea(triangle), 6, accuracy: 1e-9)
    }

    func testPlanArea() {
        let square = [Vec2(0, 0), Vec2(2, 0), Vec2(2, 2), Vec2(0, 2)]
        XCTAssertEqual(Geometry.polygonArea(square), 4, accuracy: 1e-9)
    }

    func testVerticalSegment() {
        let info = SegmentInfo(from: Vec3(0, 0, 0), to: Vec3(0, 2, 0))
        XCTAssertEqual(info.length, 2, accuracy: 1e-9)
        XCTAssertEqual(info.horizontal, 0, accuracy: 1e-9)
        XCTAssertEqual(info.vertical, 2, accuracy: 1e-9)
        XCTAssertEqual(info.angleFromLevel, 90, accuracy: 1e-9)
        XCTAssertTrue(info.isPlumb)
        XCTAssertFalse(info.isLevel)
    }

    func testLevelSegment() {
        let info = SegmentInfo(from: Vec3(0, 1, 0), to: Vec3(3, 1, 4))
        XCTAssertEqual(info.length, 5, accuracy: 1e-9)
        XCTAssertEqual(info.horizontal, 5, accuracy: 1e-9)
        XCTAssertEqual(info.angleFromLevel, 0, accuracy: 1e-9)
        XCTAssertTrue(info.isLevel)
    }

    func testCentroid() {
        let c = Geometry.centroid([Vec3(0, 0, 0), Vec3(2, 0, 0), Vec3(2, 0, 2), Vec3(0, 0, 2)])
        XCTAssertEqual(c, Vec3(1, 0, 1))
    }
}
