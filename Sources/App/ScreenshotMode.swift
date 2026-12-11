import SwiftUI

/// App Store screenshots. Scripts/app_store_screenshots.py launches the app in the simulator with
/// `-screenshot <scene>`; the app then shows sample data instead of saved data, and saves nothing.
/// Camera screens can't run in the simulator, so those screenshots come from a real iPhone.
enum ScreenshotScene: String, CaseIterable {
    case home
    case windows
    case curtains
    case listing
    case rooms
    case saved
    case tutorial

    static let current: ScreenshotScene? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshot"), index + 1 < arguments.count else { return nil }
        return ScreenshotScene(rawValue: arguments[index + 1])
    }()

    var tab: RootView.Tab {
        switch self {
        case .home: return .home
        case .windows, .curtains, .listing: return .plan
        case .rooms: return .plan
        case .saved, .tutorial: return .saved
        }
    }
}

/// Sample measurements, windows and a room for screenshots.
enum SampleData {
    private static func hoursAgo(_ hours: Double) -> Date { Date().addingTimeInterval(-hours * 3600) }

    static let livingRoomWindow = SavedWindow(
        date: hoursAgo(2),
        name: String(localized: "Living room window"),
        measurements: WindowMeasurements(frameWidth: 1.96, frameTopHeight: 2.14, sillHeight: 0.86, ceilingHeight: 2.44),
        preferences: CurtainPreferences())

    static let windows: [SavedWindow] = [
        livingRoomWindow,
        SavedWindow(date: hoursAgo(30), name: String(localized: "Kitchen window"),
                    measurements: WindowMeasurements(frameWidth: 1.22, frameTopHeight: 2.06, sillHeight: 1.07),
                    preferences: CurtainPreferences(style: .sill))
    ]

    static let measurements: [MeasurementRecord] = [
        MeasurementRecord(date: hoursAgo(1), title: String(localized: "Bedroom window"), kind: .distance, value: 1.962,
                          horizontal: 1.962, vertical: 0.004, angleFromLevel: 0.1, aboveFloor: 2.14,
                          samples: 3, spread: 0.003),
        MeasurementRecord(date: hoursAgo(3), title: String(localized: "Sofa wall"), kind: .distance, value: 3.418,
                          horizontal: 3.418, vertical: 0.002, angleFromLevel: 0, aboveFloor: 0.42),
        MeasurementRecord(date: hoursAgo(26), title: String(localized: "Hallway ceiling"), kind: .height, value: 2.437),
        MeasurementRecord(date: hoursAgo(50), title: String(localized: "Rug"), kind: .area, value: 5.94, perimeter: 9.8)
    ]

    static let livingRoom: RoomRecord = {
        let height = 2.44
        let segments = [
            PlanSegment(start: Vec2(0, 0), end: Vec2(5.2, 0), kind: .wall, height: height),
            PlanSegment(start: Vec2(5.2, 0), end: Vec2(5.2, 4.1), kind: .wall, height: height),
            PlanSegment(start: Vec2(5.2, 4.1), end: Vec2(0, 4.1), kind: .wall, height: height),
            PlanSegment(start: Vec2(0, 4.1), end: Vec2(0, 0), kind: .wall, height: height),
            PlanSegment(start: Vec2(1.62, 0), end: Vec2(3.58, 0), kind: .window, height: 1.28, bottom: 0.86),
            PlanSegment(start: Vec2(0, 2.95), end: Vec2(0, 3.86), kind: .door, height: 2.03, bottom: 0),
            PlanSegment(start: Vec2(5.2, 0.9), end: Vec2(5.2, 2.1), kind: .opening, height: 2.1, bottom: 0)
        ]
        let objects = [
            PlanObject(name: "Sofa", center: Vec2(2.6, 3.55), size: Vec2(2.15, 0.92), rotation: 0),
            PlanObject(name: "Table", center: Vec2(2.6, 2.2), size: Vec2(1.2, 0.6), rotation: 0),
            PlanObject(name: "Television", center: Vec2(0.25, 1.5), size: Vec2(1.45, 0.4), rotation: Double.pi / 2),
            PlanObject(name: "Storage", center: Vec2(4.75, 3.6), size: Vec2(0.8, 0.45), rotation: 0)
        ]
        return RoomRecord(date: hoursAgo(5), name: String(localized: "Living room"),
                          plan: FloorPlan(segments: segments, objects: objects, floorArea: 21.32, ceilingHeight: height))
    }()
}

/// The Windows tab for the screenshot scenes.
struct ScreenshotWindowsView: View {
    let scene: ScreenshotScene

    var body: some View {
        NavigationStack {
            switch scene {
            case .curtains:
                Form {
                    CurtainResultsSections(measurements: SampleData.livingRoomWindow.measurements,
                                           preferences: SampleData.livingRoomWindow.preferences)
                }
                .navigationTitle(SampleData.livingRoomWindow.name)
            case .listing:
                ListingCheckView(measurements: SampleData.livingRoomWindow.measurements,
                                 preferences: SampleData.livingRoomWindow.preferences,
                                 initialText: "42W x 84L (2 Panels)")
            default:
                WindowHelperForm(initial: SampleData.livingRoomWindow.measurements)
            }
        }
    }
}
