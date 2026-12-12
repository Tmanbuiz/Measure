import SwiftUI

/// "Will it get through?": checks a sofa, bed or fridge against a doorway, and the turn into it from a hallway.
struct PassageCheckView: View {
    @EnvironmentObject private var settings: AppSettings

    private enum Target: String, Identifiable {
        case itemWidth, itemDepth, itemHeight, doorWidth, doorHeight, hallway
        var id: String { rawValue }

        var title: String {
            switch self {
            case .itemWidth: return String(localized: "Width")
            case .itemDepth: return String(localized: "Depth")
            case .itemHeight: return String(localized: "Height")
            case .doorWidth: return String(localized: "Door width")
            case .doorHeight: return String(localized: "Door height")
            case .hallway: return String(localized: "Hallway width")
            }
        }

        var instruction: String {
            switch self {
            case .doorWidth:
                return String(localized: "Aim at one side of the opening and tap +, then the other side. Measure at the narrowest point, usually the door stops.")
            case .doorHeight:
                return String(localized: "Show the floor to the camera for a moment. Then aim at the top of the opening and tap +.")
            case .hallway:
                return String(localized: "Aim at one wall of the hallway and tap +, then the other wall, where the item has to turn.")
            case .itemHeight:
                return String(localized: "Show the floor to the camera for a moment. Then aim at the top of the item and tap +.")
            case .itemWidth, .itemDepth:
                return String(localized: "Aim at one side of the item and tap +, then the other side.")
            }
        }

        var mode: MeasureMode { self == .doorHeight || self == .itemHeight ? .height : .distance }
    }

    @State private var itemName = FitPreset.all[0].name
    @State private var width: Double? = FitPreset.all[0].size.x
    @State private var depth: Double? = FitPreset.all[0].size.z
    @State private var height: Double? = FitPreset.all[0].size.y
    @State private var pasted = ""
    @State private var doorWidth: Double?
    @State private var doorHeight: Double? = 2.03
    @State private var fromHallway = false
    @State private var hallwayWidth: Double?
    @State private var target: Target?

    var body: some View {
        Form {
            Section {
                Menu {
                    ForEach(FitPreset.all) { preset in
                        Button(preset.name) { use(preset.name, preset.size) }
                    }
                } label: {
                    LabeledContent("Item") {
                        Label(itemName, systemImage: "chevron.up.chevron.down")
                            .labelStyle(.titleAndIcon)
                    }
                }
                TextField("Or paste a size from a store", text: $pasted, axis: .vertical)
                    .onChange(of: pasted) { _, text in
                        if let size = ProductSize.parse(text), !size.isFlat {
                            use(String(localized: "Pasted size"), Vec3(size.width, size.height, size.depth))
                        }
                    }
                LengthInputRow(title: Target.itemWidth.title, hint: String(localized: "Side to side, at the widest point."),
                               value: $width) { target = .itemWidth }
                LengthInputRow(title: Target.itemDepth.title, hint: String(localized: "Front to back."),
                               value: $depth) { target = .itemDepth }
                LengthInputRow(title: Target.itemHeight.title, hint: String(localized: "Floor to top, legs included."),
                               value: $height) { target = .itemHeight }
            } header: {
                Text("What are you moving?")
            } footer: {
                Text("Measure without parts you can take off, such as legs, feet or cushions.")
            }

            Section {
                LengthInputRow(title: Target.doorWidth.title,
                               hint: String(localized: "Inside the frame, at the narrowest point."),
                               value: $doorWidth) { target = .doorWidth }
                LengthInputRow(title: Target.doorHeight.title,
                               hint: String(localized: "Floor to the top of the opening. Most doors are 2.03 m (80 in)."),
                               value: $doorHeight) { target = .doorHeight }
                Toggle("It turns in from a hallway", isOn: $fromHallway.animation())
                if fromHallway {
                    LengthInputRow(title: Target.hallway.title, hint: String(localized: "Wall to wall, where it turns."),
                                   value: $hallwayWidth) { target = .hallway }
                }
            } header: {
                Text("Doorway")
            }

            if let result {
                resultSections(result)
            } else {
                Section {
                    Text("Add the item's size and the door width to check.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Will it get through?")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .sheet(item: $target) { item in
            ARMeasureSheet(title: item.title, instruction: item.instruction, mode: item.mode) { value in
                assign(value, to: item)
            }
        }
    }

    private var result: PassageCheck.Result? {
        guard let width, let depth, let height, let doorWidth, let doorHeight,
              width > 0.02, depth > 0.02, height > 0.02, doorWidth > 0.2, doorHeight > 0.5 else { return nil }
        if fromHallway {
            guard let hallwayWidth, hallwayWidth > 0.3 else { return nil }
            return PassageCheck.check(width: width, depth: depth, height: height, doorWidth: doorWidth,
                                      doorHeight: doorHeight, hallwayWidth: hallwayWidth)
        }
        return PassageCheck.check(width: width, depth: depth, height: height, doorWidth: doorWidth,
                                  doorHeight: doorHeight)
    }

    @ViewBuilder
    private func resultSections(_ result: PassageCheck.Result) -> some View {
        Section {
            if let best = result.best, result.fits {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(best.clearance < 0.02 ? "Yes, but it's very tight" : "Yes, it should get through")
                            .font(.headline)
                        Text(String(localized: "Carry it \(best.way.localizedTitle)."))
                        Text(String(localized: "\(settings.length(best.clearance)) to spare"))
                            .foregroundStyle(.secondary)
                        if best.tilt > 0 {
                            Text(String(localized: "Tilt it about \(best.tilt.decimal(0))° in the doorway."))
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: best.clearance < 0.02 ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(best.clearance < 0.02 ? Color.orange : Color.green)
                }
            } else if result.blockedByTurn {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("It fits the doorway, but probably not the turn")
                            .font(.headline)
                        Text("It's too long to swing from the hallway into the doorway.")
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "arrow.turn.up.right").foregroundStyle(.orange)
                }
            } else {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("It won't get through this doorway")
                            .font(.headline)
                        if let best = result.best {
                            Text(String(localized: "It's \(settings.length(-best.clearance)) too big, even \(best.way.localizedTitle)."))
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                }
            }
        } header: {
            Text("Result")
        } footer: {
            Text("This treats the item as a box and the doorway as a rectangle. Leave room for hands, and protect the frame.")
        }

        let others = result.options.dropFirst().filter(\.fits).prefix(3)
        if result.fits, !others.isEmpty {
            Section("Other ways that fit") {
                ForEach(Array(others), id: \.way) { option in
                    LabeledContent(option.way.localizedTitle.capitalizedFirstLetter,
                                   value: String(localized: "\(settings.length(option.clearance)) to spare"))
                }
            }
        }

        if !result.fits {
            Section("Ideas") {
                Label("Take the door off its hinges. That gains about the door's thickness, often 3 to 4 cm (1½ in).",
                      systemImage: "door.left.hand.open")
                Label("Take off legs, feet, cushions or a headboard, then measure again.",
                      systemImage: "wrench.and.screwdriver")
                if result.blockedByTurn {
                    Label("Standing it on end in the hallway can help it turn, if the ceiling is high enough.",
                          systemImage: "arrow.up.and.down")
                }
            }
        }
    }

    private func use(_ name: String, _ size: Vec3) {
        itemName = name
        width = size.x
        depth = size.z
        height = size.y
    }

    private func assign(_ value: Double, to target: Target) {
        switch target {
        case .itemWidth: width = value
        case .itemDepth: depth = value
        case .itemHeight: height = value
        case .doorWidth: doorWidth = value
        case .doorHeight: doorHeight = value
        case .hallway: hallwayWidth = value
        }
    }
}

extension PassageCheck.Way {
    /// How to carry it, to finish "Carry it …".
    var localizedTitle: String {
        switch self {
        case .uprightEndFirst: return String(localized: "upright, one end first")
        case .onBackEndFirst: return String(localized: "on its back, one end first")
        case .uprightFrontFirst: return String(localized: "upright, front first")
        case .onEndFrontFirst: return String(localized: "standing on one end, front first")
        case .onBackTopFirst: return String(localized: "on its back, top first")
        case .onEndTopFirst: return String(localized: "standing on one end, top first")
        }
    }
}

extension String {
    var capitalizedFirstLetter: String { self.prefix(1).uppercased() + self.dropFirst() }
}
