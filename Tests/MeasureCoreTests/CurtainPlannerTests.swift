import XCTest
@testable import MeasureCore

final class CurtainPlannerTests: XCTestCase {
    /// The window measured with the iPhone: 1.96 m wide, top of the frame 2.14 m from the floor.
    let window = WindowMeasurements(frameWidth: 1.96, frameTopHeight: 2.14)

    func testExampleWindowPicks90InchCurtains() throws {
        let plan = CurtainPlanner.plan(window, CurtainPreferences())
        let best = try XCTUnwrap(plan.bestLength)
        XCTAssertEqual(best.inches, 90)
        XCTAssertEqual(best.rodTop, 2.2642, accuracy: 0.001, "Top of the rod about 226 cm up")
        XCTAssertEqual(best.hemHeight, 0.01, accuracy: 0.0005, "Ends 1 cm above the floor")
        XCTAssertEqual(plan.idealLengthInches, 89.05, accuracy: 0.01)
        XCTAssertEqual(plan.plannedRodTop, 2.24, accuracy: 1e-9)
        XCTAssertTrue(plan.warnings.isEmpty)
    }

    func testRodSizeAndSupport() {
        let plan = CurtainPlanner.plan(window, CurtainPreferences())
        XCTAssertEqual(plan.rodLength, 2.26, accuracy: 1e-9)
        XCTAssertEqual(plan.rodRangeInches, 66...120)
        XCTAssertTrue(plan.needsCenterSupport)
    }

    func testTwoPacksOf42InchPanels() throws {
        let plan = CurtainPlanner.plan(window, CurtainPreferences())
        let narrow = try XCTUnwrap(plan.widths.first { $0.panelWidthInches == 42 })
        XCTAssertEqual(narrow.panels, 4)
        XCTAssertEqual(narrow.packs, 2)
        XCTAssertEqual(narrow.fullness, 2.177, accuracy: 0.001)
        XCTAssertTrue(narrow.closesAcrossRod)
        let wide = try XCTUnwrap(plan.widths.first { $0.panelWidthInches == 52 })
        XCTAssertEqual(wide.panels, 4)
        XCTAssertEqual(wide.fullness, 2.696, accuracy: 0.001)
    }

    func test84InchCurtainsEndAboutFourCentimetresUpWithTheRodAtTheFrameTop() throws {
        let plan = CurtainPlanner.plan(window, CurtainPreferences())
        let option = try XCTUnwrap(plan.lengths.first { $0.inches == 84 })
        XCTAssertEqual(option.fit, .good)
        XCTAssertEqual(option.rodTop, 2.14, accuracy: 1e-9)
        XCTAssertEqual(option.hemHeight, 0.0382, accuracy: 0.0005)
    }

    func testShortAndLongSizesAreFlagged() throws {
        let plan = CurtainPlanner.plan(window, CurtainPreferences())
        XCTAssertEqual(plan.lengths.first { $0.inches == 72 }?.fit, .tooShort)
        XCTAssertEqual(plan.lengths.first { $0.inches == 108 }?.fit, .tooLong)
        let long = try XCTUnwrap(plan.lengths.first { $0.inches == 108 })
        XCTAssertLessThan(long.hemHeight, 0, "108 in would lie on the floor")
    }

    func testCeilingLimitsTheRod() throws {
        var low = window
        low.ceilingHeight = 2.35
        let plan = CurtainPlanner.plan(low, CurtainPreferences())
        XCTAssertEqual(plan.maxRodTop, 2.31, accuracy: 1e-9)
        XCTAssertEqual(plan.lengths.first { $0.inches == 95 }?.fit, .tooLong)
        XCTAssertEqual(try XCTUnwrap(plan.bestLength).inches, 90)
    }

    func testHeaterRaisesTheBottomOfTheCurtain() throws {
        var heated = window
        heated.heaterTopHeight = 0.25
        heated.sillHeight = 0.95
        let plan = CurtainPlanner.plan(heated, CurtainPreferences())
        XCTAssertEqual(plan.targetHem, 0.55, accuracy: 1e-9)
        let raised = plan.warnings.compactMap { warning -> Double? in
            if case .heaterRaisedHem(let height) = warning { return height }
            return nil
        }
        XCTAssertEqual(raised.count, 1)
        XCTAssertEqual(raised.first ?? 0, 0.55, accuracy: 1e-9)
        let best = try XCTUnwrap(plan.bestLength)
        XCTAssertGreaterThanOrEqual(best.hemHeight, 0.53, "Stays clear of the heater")
        XCTAssertTrue([63.0, 72.0].contains(best.inches))
    }

    func testRingsHangLowerSoAShorterCurtainFits() throws {
        let plan = CurtainPlanner.plan(window, CurtainPreferences(heading: .rings))
        XCTAssertEqual(plan.idealLengthInches, 86.05, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(plan.bestLength).inches, 84)
    }

    func testSillLengthUsesShortCurtains() throws {
        var withSill = window
        withSill.sillHeight = 0.9
        let plan = CurtainPlanner.plan(withSill, CurtainPreferences(style: .sill))
        XCTAssertEqual(plan.targetHem, 0.91, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(plan.bestLength).inches, 54)
    }

    func testSillStylesAskForTheSillHeight() {
        let plan = CurtainPlanner.plan(window, CurtainPreferences(style: .belowSill))
        XCTAssertTrue(plan.warnings.contains(.needsSillHeight))
        XCTAssertEqual(plan.targetHem, CurtainPlanner.floorClearance, accuracy: 1e-9)
    }

    func testListingCheckFor42By84() throws {
        let check = CurtainPlanner.check(ListingSize(panelWidthInches: 42, panelLengthInches: 84), window: window,
                                         preferences: CurtainPreferences())
        XCTAssertEqual(check.panelsNeeded, 4)
        XCTAssertEqual(check.packsNeeded, 2)
        XCTAssertFalse(check.packOptions[0].closesAcrossRod, "One pack is too narrow")
        XCTAssertEqual(check.packOptions[0].fullness, 1.089, accuracy: 0.001)
        XCTAssertTrue(check.packOptions[1].closesAcrossRod)
        XCTAssertEqual(check.length.fit, .good)
        XCTAssertEqual(check.length.hemHeight, 0.0382, accuracy: 0.0005)
    }

    func testPanelsAreAlwaysEven() {
        XCTAssertEqual(CurtainPlanner.evenPanels(needed: 1.0, panelWidth: 1.0), 2)
        XCTAssertEqual(CurtainPlanner.evenPanels(needed: 2.01, panelWidth: 1.0), 4)
        XCTAssertEqual(CurtainPlanner.evenPanels(needed: 4.0, panelWidth: 1.0), 4)
    }
}

final class ListingParseTests: XCTestCase {
    func testAmazonStyleSize() throws {
        let size = try XCTUnwrap(ListingSize.parse("42W x 84L inch (2 Panels)"))
        XCTAssertEqual(size.panelWidthInches, 42)
        XCTAssertEqual(size.panelLengthInches, 84)
        XCTAssertEqual(size.panelsPerPack, 2)
    }

    func testOtherWritings() throws {
        XCTAssertEqual(ListingSize.parse("Size: 52W × 108L inch (2 Panels)")?.panelLengthInches, 108)
        XCTAssertEqual(ListingSize.parse("52\" x 90\" curtains")?.panelWidthInches, 52)
        XCTAssertEqual(ListingSize.parse("1 Panel, 50 x 95 in")?.panelsPerPack, 1)
        XCTAssertEqual(ListingSize.parse("100 x 84 inches")?.panelsPerPack, 2, "Two panels unless the listing says otherwise")
    }

    func testMetricCurtainListingConvertsCentimetres() throws {
        let listing = try XCTUnwrap(ListingSize.parse("140 cm x 220 cm (2 Panels)"))
        XCTAssertEqual(listing.panelWidthInches, 140 / 2.54, accuracy: 0.0001)
        XCTAssertEqual(listing.panelLengthInches, 220 / 2.54, accuracy: 0.0001)
        XCTAssertEqual(listing.panelsPerPack, 2)
    }

    func testMillimetresAndDecimalCommas() throws {
        let listing = try XCTUnwrap(ListingSize.parse("1400 mm × 2200 mm (1 Panel)"))
        XCTAssertEqual(listing.panelWidthInches, 1400 / 25.4, accuracy: 0.0001)
        XCTAssertEqual(listing.panelLengthInches, 2200 / 25.4, accuracy: 0.0001)
        let french = try XCTUnwrap(ListingSize.parse("140,5 cm x 220,5 cm"))
        XCTAssertEqual(french.panelWidthInches, 140.5 / 2.54, accuracy: 0.0001)
    }

    func testUnlabelledListingDefaultsToInchesAndRejectsInvalidDimensions() {
        XCTAssertEqual(ListingSize.parse("42W x 84L (2 Panels)")?.panelWidthInches, 42)
        XCTAssertNil(ListingSize.parse("0 cm x 0 cm"))
        XCTAssertNil(ListingSize.parse("5000 mm x 7000 mm"))
    }

    func testRetailerWordingWithWideAndLongLabels() throws {
        let listing = try XCTUnwrap(ListingSize.parse("52 inches wide x 90 inches long (2 panels)"))
        XCTAssertEqual(listing.panelWidthInches, 52, accuracy: 0.0001)
        XCTAssertEqual(listing.panelLengthInches, 90, accuracy: 0.0001)
    }

    func testListingOptionsIncludeRecommendedLargePackCount() {
        let window = WindowMeasurements(frameWidth: 5, frameTopHeight: 2.3)
        let check = CurtainPlanner.check(ListingSize(panelWidthInches: 42, panelLengthInches: 84),
                                         window: window, preferences: CurtainPreferences())
        XCTAssertGreaterThan(check.packsNeeded, 4)
        XCTAssertTrue(check.packOptions.contains { $0.packs == check.packsNeeded })
    }

    func testNoSize() {
        XCTAssertNil(ListingSize.parse("Blue beige curtains"))
    }
}
