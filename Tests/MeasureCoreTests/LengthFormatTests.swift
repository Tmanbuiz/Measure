import XCTest
@testable import MeasureCore

final class LengthFormatTests: XCTestCase {
    func testMetric() {
        XCTAssertEqual(LengthFormat.metric(2.35), "2.35 m")
        XCTAssertEqual(LengthFormat.metric(0.864), "86.4 cm")
        XCTAssertEqual(LengthFormat.metric(-0.05), "-5.0 cm")
        XCTAssertEqual(LengthFormat.centimetres(1.96), "196 cm")
        XCTAssertEqual(LengthFormat.centimetres(0.0382, decimals: 1), "3.8 cm")
    }

    func testImperialFeetAndInches() {
        XCTAssertEqual(LengthFormat.imperial(2.35), "7′ 8½″")
        XCTAssertEqual(LengthFormat.imperial(1.96), "6′ 5⅛″")
        XCTAssertEqual(LengthFormat.imperial(LengthFormat.metres(fromInches: 11.99)), "1′ 0″", "Rounds up into the next foot")
        XCTAssertEqual(LengthFormat.imperial(LengthFormat.metres(fromInches: 0.5)), "½″")
    }

    func testSixteenths() {
        XCTAssertEqual(LengthFormat.imperial(LengthFormat.metres(fromInches: 3.1875), fraction: 16), "3 3/16″")
        XCTAssertEqual(LengthFormat.imperial(LengthFormat.metres(fromInches: 3.25), fraction: 16), "3¼″")
    }

    func testInchesForProductSizes() {
        XCTAssertEqual(LengthFormat.inches(LengthFormat.metres(fromInches: 84)), "84 in")
        XCTAssertEqual(LengthFormat.inches(LengthFormat.metres(fromInches: 89.25)), "89¼ in")
    }

    func testArea() {
        XCTAssertEqual(LengthFormat.area(4.5, system: .metric), "4.50 m²")
        XCTAssertEqual(LengthFormat.area(1, system: .imperial), "10.8 ft²")
    }

    func testStringFollowsUnitSystem() {
        XCTAssertEqual(LengthFormat.string(2.35, system: .metric), "2.35 m")
        XCTAssertEqual(LengthFormat.string(2.35, system: .imperial), "7′ 8½″")
        XCTAssertEqual(UnitSystem.metric.other, .imperial)
    }
}
