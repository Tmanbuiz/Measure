import XCTest
@testable import MeasureCore

private let inch = 0.0254

final class ProductSizeTests: XCTestCase {
    private func assertSize(_ text: String, _ width: Double, _ depth: Double, _ height: Double?,
                            file: StaticString = #filePath, line: UInt = #line) {
        guard let size = ProductSize.parse(text) else {
            return XCTFail("Couldn't read \(text)", file: file, line: line)
        }
        XCTAssertEqual(size.width, width, accuracy: 0.0005, text, file: file, line: line)
        XCTAssertEqual(size.depth, depth, accuracy: 0.0005, text, file: file, line: line)
        if let height {
            XCTAssertFalse(size.isFlat, text, file: file, line: line)
            XCTAssertEqual(size.height, height, accuracy: 0.0005, text, file: file, line: line)
        } else {
            XCTAssertTrue(size.isFlat, text, file: file, line: line)
        }
    }

    func testInchesWithLetters() {
        assertSize("84\"W x 36\"D x 34\"H", 84 * inch, 36 * inch, 34 * inch)
        assertSize("84”W × 36”D × 34”H", 84 * inch, 36 * inch, 34 * inch)
        assertSize("84W x 36D x 34H in", 84 * inch, 36 * inch, 34 * inch)
        assertSize("W 84 x D 36 x H 34 in", 84 * inch, 36 * inch, 34 * inch)
        assertSize("84.5\" W x 37\" D x 33\" H", 84.5 * inch, 37 * inch, 33 * inch)
    }

    func testLettersInAnyOrder() {
        assertSize("Overall: 34'' H x 84'' W x 36'' D", 84 * inch, 36 * inch, 34 * inch)
        assertSize("L 213 x W 91 x H 86 cm", 2.13, 0.91, 0.86)
        assertSize("Width: 84 in, Depth: 36 in, Height: 34 in", 84 * inch, 36 * inch, 34 * inch)
    }

    func testMetricWithoutLetters() {
        assertSize("213 x 91 x 86 cm", 2.13, 0.91, 0.86)
        assertSize("2100 x 900 x 850 mm", 2.1, 0.9, 0.85)
        assertSize("Dimensions: 30.5 x 20,5 x 40 cm", 0.305, 0.205, 0.40)
    }

    func testTwoSizesAreFlat() {
        assertSize("8' x 10'", 8 * 0.3048, 10 * 0.3048, nil)
        assertSize("200 x 300 cm rug", 2.0, 3.0, nil)
        XCTAssertEqual(ProductSize.parse("5 x 8 ft")?.height, ProductSize.flatHeight)
    }

    func testRejectsTextWithoutASize() {
        XCTAssertNil(ProductSize.parse("Sofa, grey"))
        XCTAssertNil(ProductSize.parse("1 x 2 mm"))
        XCTAssertNil(ProductSize.parse("84"))
        XCTAssertNil(ProductSize.parse(""))
    }
}

final class PassageCheckTests: XCTestCase {
    private let sofa = (width: 2.10, depth: 0.90, height: 0.85)

    func testSofaTooBigForA32InchDoor() {
        let result = PassageCheck.check(width: sofa.width, depth: sofa.depth, height: sofa.height,
                                        doorWidth: 0.81, doorHeight: 2.03)
        XCTAssertFalse(result.fits)
        XCTAssertEqual(result.best?.way, .onBackEndFirst)
        XCTAssertEqual(result.best?.clearance ?? 0, -0.04, accuracy: 0.001)
    }

    func testSofaGoesOnItsBackThroughA36InchDoor() {
        let result = PassageCheck.check(width: sofa.width, depth: sofa.depth, height: sofa.height,
                                        doorWidth: 0.91, doorHeight: 2.03)
        XCTAssertTrue(result.fits)
        // Upright leaves only 1 cm, so on its back (6 cm) comes first.
        XCTAssertEqual(result.best?.way, .onBackEndFirst)
        XCTAssertEqual(result.best?.tilt, 0)
        XCTAssertEqual(result.best?.clearance ?? 0, 0.06, accuracy: 0.001)
    }

    func testHallwayTurnCanBlockALongSofa() {
        let result = PassageCheck.check(width: sofa.width, depth: sofa.depth, height: sofa.height,
                                        doorWidth: 0.91, doorHeight: 2.03, hallwayWidth: 0.91)
        XCTAssertFalse(result.fits)
        XCTAssertTrue(result.blockedByTurn)
        // A wide enough hallway lets it turn.
        let wide = PassageCheck.check(width: sofa.width, depth: sofa.depth, height: sofa.height,
                                      doorWidth: 0.91, doorHeight: 2.03, hallwayWidth: 2.2)
        XCTAssertTrue(wide.fits)
    }

    func testFridgeGoesUprightFrontFirst() {
        let result = PassageCheck.check(width: 0.76, depth: 0.80, height: 1.78, doorWidth: 0.81, doorHeight: 2.03)
        XCTAssertTrue(result.fits)
        XCTAssertEqual(result.best?.way, .uprightFrontFirst)
        XCTAssertEqual(result.best?.clearance ?? 0, 0.05, accuracy: 0.001)
    }

    func testCornerFormula() {
        // A thin pole between two 1 m passages: (1^(2/3) + 1^(2/3))^(3/2) = 2√2.
        XCTAssertEqual(PassageCheck.longestAroundCorner(width: 0, passageA: 1, passageB: 1), 2 * 2.squareRoot(), accuracy: 0.001)
        // Width w between equal passages a: 2√2·a − 2w.
        XCTAssertEqual(PassageCheck.longestAroundCorner(width: 0.85, passageA: 0.91, passageB: 0.91),
                       2 * 2.squareRoot() * 0.91 - 2 * 0.85, accuracy: 0.001)
    }

    func testShortItemNeedsNoTurn() {
        XCTAssertTrue(PassageCheck.canTurn(length: 0.85, width: 0.80, hallway: 1.0, doorway: 0.81))
        XCTAssertFalse(PassageCheck.canTurn(length: 0.85, width: 1.1, hallway: 1.0, doorway: 0.81))
    }
}

final class RoomMaterialsTests: XCTestCase {
    /// A 4 × 3 m room, 2.5 m high, with a 0.9 × 2.0 m door and a 1.2 × 1.2 m window.
    private var room: FloorPlan {
        let h = 2.5
        let segments = [
            PlanSegment(start: Vec2(0, 0), end: Vec2(4, 0), kind: .wall, height: h),
            PlanSegment(start: Vec2(4, 0), end: Vec2(4, 3), kind: .wall, height: h),
            PlanSegment(start: Vec2(4, 3), end: Vec2(0, 3), kind: .wall, height: h),
            PlanSegment(start: Vec2(0, 3), end: Vec2(0, 0), kind: .wall, height: h),
            PlanSegment(start: Vec2(1, 0), end: Vec2(1.9, 0), kind: .door, height: 2.0, bottom: 0),
            PlanSegment(start: Vec2(4, 1), end: Vec2(4, 2.2), kind: .window, height: 1.2, bottom: 0.9)
        ]
        return FloorPlan(segments: segments, floorArea: 12, ceilingHeight: h)
    }

    func testPaintAndFlooring() {
        let materials = RoomMaterials.estimate(room, options: .init(boxCoverage: 2.0))
        XCTAssertEqual(materials.openingArea, 1.8 + 1.44, accuracy: 0.001)
        XCTAssertEqual(materials.wallArea, 35 - 3.24, accuracy: 0.001)
        XCTAssertEqual(materials.paintLitres, 31.76 * 2 / (37.16 / 3.785), accuracy: 0.01)
        XCTAssertEqual(materials.paintCans, 2)
        XCTAssertTrue(materials.floorIsFromScan)
        XCTAssertEqual(materials.flooringArea, 13.2, accuracy: 0.001)
        XCTAssertEqual(materials.flooringBoxes, 7)
        // 14 m of wall less the 0.9 m door, plus 10%.
        XCTAssertEqual(materials.baseboardLength, 13.1 * 1.1, accuracy: 0.001)
        XCTAssertEqual(materials.baseboardPieces, 6)
    }

    func testCeilingAddsToPaint() {
        let materials = RoomMaterials.estimate(room, options: .init(coats: 2, includeCeiling: true))
        XCTAssertEqual(materials.paintArea, 31.76 + 12, accuracy: 0.001)
        XCTAssertEqual(materials.paintCans, 3)
        XCTAssertNil(materials.flooringBoxes)
    }

    func testRoundUpIgnoresRoundingDust() {
        XCTAssertEqual(RoomMaterials.roundUp(2.0000000001), 2)
        XCTAssertEqual(RoomMaterials.roundUp(2.01), 3)
        XCTAssertEqual(RoomMaterials.roundUp(0), 0)
    }
}

final class DepthPhotoTests: XCTestCase {
    private let camera = DepthCamera(fx: 1500, fy: 1500, cx: 960, cy: 720, imageWidth: 1920, imageHeight: 1440)

    private func flatMap(depth: Float, confidence: UInt8 = 2) -> DepthMap {
        DepthMap(width: 256, height: 192, depth: [Float](repeating: depth, count: 256 * 192),
                 confidence: [UInt8](repeating: confidence, count: 256 * 192))!
    }

    func testUprightPointsMapToTheLandscapeCameraImage() {
        // The centre stays the centre; the top-left of the upright photo is the bottom-left of the camera image.
        XCTAssertEqual(DepthPhotoGeometry.cameraPixel(fromUpright: Vec2(0.5, 0.5), camera: camera), Vec2(960, 720))
        XCTAssertEqual(DepthPhotoGeometry.cameraPixel(fromUpright: Vec2(0, 0), camera: camera), Vec2(0, 1440))
        XCTAssertEqual(DepthPhotoGeometry.cameraPixel(fromUpright: Vec2(1, 0), camera: camera), Vec2(0, 0))
    }

    func testDistanceOnAFlatWall() {
        // 0.5 → 0.75 down the upright photo is 480 camera pixels at 2 m with a 1500 px lens: 0.64 m.
        let distance = DepthPhotoGeometry.distance(from: Vec2(0.5, 0.5), to: Vec2(0.5, 0.75),
                                                   map: flatMap(depth: 2), camera: camera)
        XCTAssertEqual(distance?.metres ?? 0, 0.64, accuracy: 0.0001)
        XCTAssertEqual(distance?.confident, true)
    }

    func testLowConfidenceOrFarIsNotConfident() {
        let unsure = DepthPhotoGeometry.distance(from: Vec2(0.5, 0.5), to: Vec2(0.5, 0.75),
                                                 map: flatMap(depth: 2, confidence: 0), camera: camera)
        XCTAssertEqual(unsure?.metres ?? 0, 0.64, accuracy: 0.0001)
        XCTAssertEqual(unsure?.confident, false)
        let far = DepthPhotoGeometry.distance(from: Vec2(0.5, 0.5), to: Vec2(0.5, 0.75),
                                              map: flatMap(depth: 4.5), camera: camera)
        XCTAssertEqual(far?.confident, false)
    }

    func testNoDepthGivesNoDistance() {
        XCTAssertNil(DepthPhotoGeometry.distance(from: Vec2(0.5, 0.5), to: Vec2(0.5, 0.75),
                                                 map: flatMap(depth: 0), camera: camera))
    }

    func testDepthMapRoundTrip() throws {
        let map = try XCTUnwrap(DepthMap(width: 2, height: 2, depth: [1.5, 2.25, 0, 3.125], confidence: [2, 1, 0, 2]))
        let data = map.encoded()
        XCTAssertEqual(data.count, 20)
        XCTAssertEqual(DepthMap(data: data, width: 2, height: 2), map)
        XCTAssertNil(DepthMap(data: data, width: 3, height: 2))
    }

    func testRecordsDecodeWithoutLines() throws {
        let record = DepthPhotoRecord(title: "Hall", imageFile: "a.jpg", depthFile: "a.depth", depthWidth: 256,
                                      depthHeight: 192, camera: camera)
        let data = try JSONEncoder().encode(record)
        XCTAssertEqual(try JSONDecoder().decode(DepthPhotoRecord.self, from: data), record)
    }
}
