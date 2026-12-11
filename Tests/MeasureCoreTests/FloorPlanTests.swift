import XCTest
@testable import MeasureCore

final class FloorPlanTests: XCTestCase {
    func roomPlan() -> FloorPlan {
        // A 4 m × 3 m room.
        let walls = [
            PlanBuilder.segment(center: Vec2(2, 0), direction: Vec2(1, 0), length: 4, kind: .wall, height: 2.4),
            PlanBuilder.segment(center: Vec2(4, 1.5), direction: Vec2(0, 1), length: 3, kind: .wall, height: 2.4),
            PlanBuilder.segment(center: Vec2(2, 3), direction: Vec2(-1, 0), length: 4, kind: .wall, height: 2.4),
            PlanBuilder.segment(center: Vec2(0, 1.5), direction: Vec2(0, -1), length: 3, kind: .wall, height: 2.4)
        ]
        let window = PlanBuilder.segment(center: Vec2(2, 0), direction: Vec2(1, 0), length: 1.2, kind: .window, height: 1.2)
        return FloorPlan(segments: walls + [window], ceilingHeight: 2.4)
    }

    func testProjectAndLinkedRecordsSurviveEncoding() throws {
        let project = MeasureProject(name: "Renovation")
        let measurement = MeasurementRecord(title: "Desk wall", kind: .distance, value: 2.3,
                                            projectID: project.id)
        let projectData = try JSONEncoder().encode(project)
        let measurementData = try JSONEncoder().encode(measurement)
        XCTAssertEqual(try JSONDecoder().decode(MeasureProject.self, from: projectData), project)
        XCTAssertEqual(try JSONDecoder().decode(MeasurementRecord.self, from: measurementData).projectID, project.id)
    }

    func testLegacyRecordWithoutProjectIDIsReadable() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","date":0,"title":"Legacy","kind":"distance","value":1.2}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let record = try decoder.decode(MeasurementRecord.self, from: Data(json.utf8))
        XCTAssertNil(record.projectID)
    }

    func testSegmentFromCentre() {
        let segment = PlanBuilder.segment(center: Vec2(1, 1), direction: Vec2(2, 0), length: 4, kind: .wall, height: 2.4)
        XCTAssertEqual(segment.start, Vec2(-1, 1))
        XCTAssertEqual(segment.end, Vec2(3, 1))
        XCTAssertEqual(segment.length, 4, accuracy: 1e-9)
    }

    func testWallsAndTotals() {
        let plan = roomPlan()
        XCTAssertEqual(plan.walls.count, 4)
        XCTAssertEqual(plan.openingsAndFixtures.count, 1)
        XCTAssertEqual(plan.totalWallLength, 14, accuracy: 1e-9)
    }

    func testBoundsAndAreaEstimate() throws {
        var plan = roomPlan()
        let box = try XCTUnwrap(plan.bounds)
        XCTAssertEqual(box.width, 4, accuracy: 1e-9)
        XCTAssertEqual(box.height, 3, accuracy: 1e-9)
        let estimate = try XCTUnwrap(plan.areaEstimate)
        XCTAssertEqual(estimate.value, 12, accuracy: 1e-9)
        XCTAssertFalse(estimate.isExact)
        plan.floorArea = 11.6
        XCTAssertEqual(try XCTUnwrap(plan.areaEstimate).value, 11.6, accuracy: 1e-9)
        XCTAssertFalse(try XCTUnwrap(plan.areaEstimate).isExact)
    }

    func testLayoutKeepsThePlanInsideThePadding() throws {
        let plan = roomPlan()
        let layout = PlanLayout(plan: plan, width: 300, height: 400, padding: 20)
        let box = try XCTUnwrap(plan.bounds)
        let topLeft = layout.map(Vec2(box.minX, box.minY))
        let bottomRight = layout.map(Vec2(box.maxX, box.maxY))
        XCTAssertGreaterThanOrEqual(topLeft.x, 20 - 1e-9)
        XCTAssertGreaterThanOrEqual(topLeft.y, 20 - 1e-9)
        XCTAssertLessThanOrEqual(bottomRight.x, 280 + 1e-9)
        XCTAssertLessThanOrEqual(bottomRight.y, 380 + 1e-9)
        XCTAssertEqual(layout.scale, 65, accuracy: 1e-9, "260 points across 4 m")
    }

    func testObjectCorners() {
        let bed = PlanObject(name: "Bed", center: .zero, size: Vec2(2, 1), rotation: 0)
        let corners = bed.corners
        XCTAssertEqual(corners.count, 4)
        XCTAssertEqual(corners[0].x, 1, accuracy: 1e-9)
        XCTAssertEqual(corners[0].y, 0.5, accuracy: 1e-9)
        XCTAssertEqual(corners[2].x, -1, accuracy: 1e-9)
        XCTAssertEqual(corners[2].y, -0.5, accuracy: 1e-9)
    }

    func testPlanSurvivesSaving() throws {
        let plan = roomPlan()
        let data = try JSONEncoder().encode(plan)
        XCTAssertEqual(try JSONDecoder().decode(FloorPlan.self, from: data), plan)
    }
}

final class FloorPlanWindowTests: XCTestCase {
    func testWindowHeightsAboveTheFloor() throws {
        let window = PlanBuilder.segment(center: Vec2(1, 0), direction: Vec2(1, 0), length: 1.2, kind: .window,
                                         height: 1.4, bottom: 0.9)
        let plan = FloorPlan(segments: [window])
        let found = try XCTUnwrap(plan.windows.first)
        XCTAssertEqual(found.bottom ?? 0, 0.9, accuracy: 1e-9)
        XCTAssertEqual(found.top ?? 0, 2.3, accuracy: 1e-9)
    }

    func testOlderSavedScansStillLoad() throws {
        // Saved before windows kept their height above the floor.
        let json = #"{"segments":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","start":{"x":0,"y":0},"end":{"x":1,"y":0},"kind":"window","height":1.2}],"objects":[]}"#
        let plan = try JSONDecoder().decode(FloorPlan.self, from: Data(json.utf8))
        XCTAssertNil(plan.windows.first?.bottom)
        XCTAssertNil(plan.windows.first?.top)
    }

    func testOlderSavedMeasurementsStillLoad() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","date":0,"title":"Window","kind":"distance","value":1.96}"#
        let record = try JSONDecoder().decode(MeasurementRecord.self, from: Data(json.utf8))
        XCTAssertNil(record.samples)
        XCTAssertNil(record.spread)
        XCTAssertEqual(record.value, 1.96, accuracy: 1e-9)
    }
}
