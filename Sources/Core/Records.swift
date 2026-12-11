import Foundation

public enum MeasurementKind: String, Codable, CaseIterable {
    case distance
    case height
    case area

    public var title: String {
        switch self {
        case .distance: return "Distance"
        case .height: return "Height"
        case .area: return "Area"
        }
    }

    public var symbol: String {
        switch self {
        case .distance: return "ruler"
        case .height: return "arrow.up.and.down"
        case .area: return "square.dashed"
        }
    }
}

/// A named local project that groups rooms, windows and individual measurements.
public struct MeasureProject: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var date: Date

    public init(id: UUID = UUID(), name: String, date: Date = Date()) {
        self.id = id
        self.name = name
        self.date = date
    }
}

/// A saved tape-measure reading.
public struct MeasurementRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var date: Date
    public var title: String
    public var kind: MeasurementKind
    /// Metres for distance and height, square metres for area.
    public var value: Double
    public var horizontal: Double?
    public var vertical: Double?
    public var angleFromLevel: Double?
    /// Height of the line above the floor, when the floor was found.
    public var aboveFloor: Double?
    public var perimeter: Double?
    /// Photo file name in the app's Photos folder.
    public var photoFile: String?
    /// When the value is the average of repeated readings: how many, and the ± between them.
    public var samples: Int?
    public var spread: Double?
    public var projectID: UUID?

    public init(id: UUID = UUID(), date: Date = Date(), title: String, kind: MeasurementKind, value: Double,
                horizontal: Double? = nil, vertical: Double? = nil, angleFromLevel: Double? = nil,
                aboveFloor: Double? = nil, perimeter: Double? = nil, photoFile: String? = nil,
                samples: Int? = nil, spread: Double? = nil, projectID: UUID? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.kind = kind
        self.value = value
        self.horizontal = horizontal
        self.vertical = vertical
        self.angleFromLevel = angleFromLevel
        self.aboveFloor = aboveFloor
        self.perimeter = perimeter
        self.photoFile = photoFile
        self.samples = samples
        self.spread = spread
        self.projectID = projectID
    }
}

/// A saved room scan.
public struct RoomRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var date: Date
    public var name: String
    public var plan: FloorPlan
    /// 3D model file name (USDZ) in the app's Rooms folder.
    public var modelFile: String?
    public var projectID: UUID?

    public init(id: UUID = UUID(), date: Date = Date(), name: String, plan: FloorPlan, modelFile: String? = nil,
                projectID: UUID? = nil) {
        self.id = id
        self.date = date
        self.name = name
        self.plan = plan
        self.modelFile = modelFile
        self.projectID = projectID
    }
}

/// A saved window, with the choices made in the curtain helper.
public struct SavedWindow: Codable, Equatable, Identifiable {
    public var id: UUID
    public var date: Date
    public var name: String
    public var measurements: WindowMeasurements
    public var preferences: CurtainPreferences
    public var projectID: UUID?

    public init(id: UUID = UUID(), date: Date = Date(), name: String, measurements: WindowMeasurements,
                preferences: CurtainPreferences, projectID: UUID? = nil) {
        self.id = id
        self.date = date
        self.name = name
        self.measurements = measurements
        self.preferences = preferences
        self.projectID = projectID
    }
}
