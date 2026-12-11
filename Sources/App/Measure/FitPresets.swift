import Foundation

/// Common furniture and appliance sizes for "Will it fit?". Width × height × depth, in metres.
struct FitPreset: Identifiable {
    let id: String
    let name: String
    let size: Vec3

    static let all: [FitPreset] = [
        FitPreset(id: "sofa3", name: String(localized: "Sofa, 3 seats"), size: Vec3(2.10, 0.85, 0.90)),
        FitPreset(id: "loveseat", name: String(localized: "Loveseat"), size: Vec3(1.50, 0.85, 0.90)),
        FitPreset(id: "armchair", name: String(localized: "Armchair"), size: Vec3(0.85, 0.95, 0.90)),
        FitPreset(id: "bedTwin", name: String(localized: "Twin bed"), size: Vec3(1.00, 0.55, 2.00)),
        FitPreset(id: "bedDouble", name: String(localized: "Double bed"), size: Vec3(1.45, 0.55, 2.00)),
        FitPreset(id: "bedQueen", name: String(localized: "Queen bed"), size: Vec3(1.60, 0.55, 2.10)),
        FitPreset(id: "bedKing", name: String(localized: "King bed"), size: Vec3(2.00, 0.55, 2.10)),
        FitPreset(id: "crib", name: String(localized: "Crib"), size: Vec3(1.40, 1.00, 0.78)),
        FitPreset(id: "dresser", name: String(localized: "Dresser"), size: Vec3(1.50, 0.80, 0.50)),
        FitPreset(id: "wardrobe", name: String(localized: "Wardrobe"), size: Vec3(1.00, 2.00, 0.60)),
        FitPreset(id: "desk", name: String(localized: "Desk"), size: Vec3(1.20, 0.75, 0.60)),
        FitPreset(id: "table6", name: String(localized: "Dining table, 6 seats"), size: Vec3(1.80, 0.75, 0.90)),
        FitPreset(id: "fridge", name: String(localized: "Fridge"), size: Vec3(0.76, 1.78, 0.80)),
        FitPreset(id: "washer", name: String(localized: "Washer or dryer"), size: Vec3(0.69, 0.98, 0.80)),
        FitPreset(id: "tv65", name: String(localized: "65-inch TV on a stand"), size: Vec3(1.45, 0.90, 0.35))
    ]
}
