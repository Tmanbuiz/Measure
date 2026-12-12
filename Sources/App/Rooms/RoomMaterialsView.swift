import SwiftUI

/// Paint, flooring and baseboard to buy for a scanned room.
struct RoomMaterialsView: View {
    @EnvironmentObject private var settings: AppSettings
    let room: RoomRecord

    @State private var coats = 2
    @State private var includeCeiling = false
    @State private var waste = 0.10
    /// What one box of flooring covers, in m² or ft² (the user's units).
    @State private var boxCoverage: Double?

    private static let squareFeetPerSquareMetre = 10.763_910_4

    private var boxSquareMetres: Double? {
        guard let boxCoverage, boxCoverage > 0 else { return nil }
        return settings.unitSystem == .metric ? boxCoverage : boxCoverage / Self.squareFeetPerSquareMetre
    }

    private var materials: RoomMaterials {
        RoomMaterials.estimate(room.plan, options: .init(coats: coats, includeCeiling: includeCeiling,
                                                          flooringWaste: waste, boxCoverage: boxSquareMetres))
    }

    var body: some View {
        let m = materials
        Form {
            Section {
                Stepper(String(localized: "Coats: \(String(coats))"), value: $coats, in: 1...4)
                Toggle("Paint the ceiling too", isOn: $includeCeiling)
                LabeledContent("Area to paint", value: settings.bothAreas(m.paintArea))
                LabeledContent("Paint") {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(localized: "\(m.paintLitres.decimal(1)) L"))
                            .font(.headline)
                        Text(String(localized: "\(m.paintCans) gallon cans (3.78 L)"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Paint")
            } footer: {
                Text(String(localized: "Walls less doors, windows and openings (\(settings.area(m.openingArea))). Based on about 37 m² (400 ft²) per gallon per coat, as most paint labels say. Check your paint's label, and buy a little extra if the colour must match later."))
            }

            Section {
                LabeledContent(m.floorIsFromScan ? String(localized: "Floor area") : String(localized: "Floor area (rough)"),
                               value: settings.bothAreas(m.floorArea))
                Picker("Extra for cuts", selection: $waste) {
                    Text(verbatim: 0.10.formatted(.percent)).tag(0.10)
                    Text("\(0.15.formatted(.percent)), for diagonal or herringbone").tag(0.15)
                }
                LabeledContent("Flooring to buy", value: settings.bothAreas(m.flooringArea))
                HStack {
                    Text("One box covers")
                    Spacer()
                    TextField(settings.unitSystem == .metric ? "m²" : String(localized: "ft²"),
                              value: $boxCoverage, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                    Text(settings.unitSystem == .metric ? "m²" : String(localized: "ft²"))
                        .foregroundStyle(.secondary)
                }
                if let boxes = m.flooringBoxes {
                    LabeledContent("Boxes to buy", value: String(boxes))
                }
            } header: {
                Text("Flooring")
            } footer: {
                if m.floorIsFromScan {
                    Text("Enter what one box covers, from the box or the store's page, to get the number of boxes.")
                } else {
                    Text("The scan didn't find the floor, so this uses the box around the walls. Check it with a tape measure.")
                }
            }

            Section {
                LabeledContent("Baseboard", value: settings.bothLengths(m.baseboardLength))
                LabeledContent("Pieces of 2.44 m (8 ft)", value: String(m.baseboardPieces))
            } header: {
                Text("Baseboard")
            } footer: {
                Text("Around the walls, less doorways and openings, plus \(0.10.formatted(.percent)) for cuts.")
            }

            Section {
                ShareLink(item: summary(m)) {
                    Label("Share the shopping list", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Room scans are close but not exact. Check the sizes that matter before you buy.")
            }
        }
        .navigationTitle("Paint and flooring")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }

    private func summary(_ m: RoomMaterials) -> String {
        var lines = [room.name]
        lines.append(String(localized: "Paint: \(m.paintLitres.decimal(1)) L, \(m.paintCans) gallon cans (3.78 L), \(String(coats)) coats, for \(settings.bothAreas(m.paintArea))"))
        lines.append(String(localized: "Flooring: \(settings.bothAreas(m.flooringArea)), with \(waste.formatted(.percent)) extra"))
        if let boxes = m.flooringBoxes {
            lines.append(String(localized: "Flooring boxes: \(boxes)"))
        }
        lines.append(String(localized: "Baseboard: \(settings.bothLengths(m.baseboardLength)), \(m.baseboardPieces) pieces of 2.44 m (8 ft)"))
        lines.append(String(localized: "Estimated with WianTribe Measure. Check key sizes before you buy."))
        return lines.joined(separator: "\n")
    }
}
