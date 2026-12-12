import SwiftUI

/// Scan rooms into floor plans and keep them. Always shown inside the Home or Plan tab's navigation,
/// so it must not start a navigation stack of its own.
struct RoomsScreen: View {
    @EnvironmentObject private var store: AppStore
    @State private var scanning = false

    var body: some View {
        List {
            Section {
                Button {
                    scanning = true
                } label: {
                    Label("Scan a room", systemImage: "camera.viewfinder")
                        .font(.headline)
                }
                .disabled(!RoomScanSupport.isSupported)
            } footer: {
                if RoomScanSupport.isSupported {
                    Text("Walk slowly around the room and point at every wall, door and window. You'll get a floor plan with each wall's length, ready to share as a PDF.")
                } else {
                    Text("Room scanning needs an iPhone Pro or iPad Pro with a LiDAR sensor.")
                }
            }

            if !store.rooms.isEmpty {
                Section("Saved rooms") {
                    ForEach(store.rooms) { room in
                        NavigationLink {
                            RoomDetailView(roomID: room.id)
                        } label: {
                            RoomRow(room: room)
                        }
                    }
                    .onDelete(perform: store.deleteRooms)
                }
            }
        }
        .navigationTitle("Rooms")
        .fullScreenCover(isPresented: $scanning) {
            RoomScanView()
        }
    }
}

struct RoomRow: View {
    @EnvironmentObject private var settings: AppSettings
    let room: RoomRecord

    init(room: RoomRecord) {
        self.room = room
    }

    var body: some View {
        HStack(spacing: 12) {
            FloorPlanView(plan: room.plan, formatLength: settings.length, showLabels: false)
                .frame(width: 56, height: 56)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name)
                    .font(.headline)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var summary: String {
        var parts: [String] = []
        if let estimate = room.plan.areaEstimate {
            parts.append(settings.area(estimate.value))
        }
        parts.append(String(localized: "\(room.plan.walls.count) walls"))
        parts.append(room.date.formatted(date: .abbreviated, time: .omitted))
        return parts.joined(separator: " · ")
    }
}

struct RoomDetailView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var settings: AppSettings
    let roomID: UUID
    @State private var pdfURL: URL?
    @State private var renaming = false
    @State private var newName = ""

    init(roomID: UUID) {
        self.roomID = roomID
    }

    var body: some View {
        if let room = store.rooms.first(where: { $0.id == roomID }) {
            content(room)
        } else {
            ContentUnavailableView("Room deleted", systemImage: "trash")
        }
    }

    private func content(_ room: RoomRecord) -> some View {
        List {
            Section {
                FloorPlanView(plan: room.plan, formatLength: settings.length)
                    .frame(height: 340)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                HStack(spacing: 14) {
                    ForEach(PlanSegment.Kind.allCases, id: \.self) { kind in
                        HStack(spacing: 4) {
                            Capsule().fill(kind.color).frame(width: 16, height: 4)
                            Text(kind.localizedTitle).font(.caption2)
                        }
                    }
                }
                .foregroundStyle(.secondary)
            }

            Section("Room") {
                if let estimate = room.plan.areaEstimate {
                    let areaTitle = estimate.isExact ? String(localized: "Floor area") : String(localized: "Floor area (rough)")
                    LabeledContent(areaTitle, value: settings.bothAreas(estimate.value))
                }
                if let ceiling = room.plan.ceilingHeight {
                    LabeledContent("Ceiling height", value: settings.bothLengths(ceiling))
                }
                LabeledContent("Walls", value: String(localized: "\(room.plan.walls.count) walls, \(settings.length(room.plan.totalWallLength)) in total"))
            }

            Section("Walls") {
                ForEach(Array(room.plan.walls.enumerated()), id: \.element.id) { item in
                    LabeledContent("Wall \(item.offset + 1)",
                                   value: String(localized: "\(settings.length(item.element.length)) long, \(settings.length(item.element.height)) high"))
                }
            }

            if !room.plan.windows.isEmpty {
                Section {
                    ForEach(Array(room.plan.windows.enumerated()), id: \.element.id) { item in
                        let window = item.element
                        if let bottom = window.bottom {
                            NavigationLink {
                                WindowHelperForm(initial: WindowMeasurements(frameWidth: window.length,
                                                                             frameTopHeight: bottom + window.height,
                                                                             sillHeight: bottom,
                                                                             ceilingHeight: room.plan.ceilingHeight),
                                                 sourceName: room.name)
                            } label: {
                                windowRow(window, number: item.offset + 1)
                            }
                        } else {
                            windowRow(window, number: item.offset + 1)
                        }
                    }
                } header: {
                    Text("Windows")
                } footer: {
                    Text("Tap a window to plan curtains or blinds for it.")
                }
            }

            let others = room.plan.openingsAndFixtures.filter { $0.kind != .window }
            if !others.isEmpty {
                Section("Doors and openings") {
                    ForEach(others) { segment in
                        LabeledContent(segment.kind.localizedTitle,
                                       value: String(localized: "\(settings.length(segment.length)) wide, \(settings.length(segment.height)) high"))
                    }
                }
            }

            if !room.plan.objects.isEmpty {
                Section("Furniture and fixtures") {
                    ForEach(room.plan.objects) { object in
                        LabeledContent(object.localizedName, value: "\(settings.length(object.size.x)) × \(settings.length(object.size.y))")
                    }
                }
            }

            Section {
                NavigationLink {
                    RoomMaterialsView(room: room)
                } label: {
                    Label("Paint and flooring", systemImage: "paintbrush")
                }
            } footer: {
                Text("How much paint, flooring and baseboard to buy for this room.")
            }

            Section {
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("Share floor plan (PDF)", systemImage: "doc.richtext")
                    }
                }
                if let file = room.modelFile {
                    ShareLink(item: store.modelURL(file)) {
                        Label("Share 3D model (USDZ)", systemImage: "cube")
                    }
                }
            } header: {
                Text("Share")
            } footer: {
                Text("Scans are close but not exact. Check the sizes that matter with a tape measure.")
            }
        }
        .navigationTitle(room.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Rename") {
                newName = room.name
                renaming = true
            }
        }
        .alert("Rename room", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { store.rename(room: room, to: trimmed) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .task(id: room.name) {
            pdfURL = makePDF(room)
        }
    }

    private func windowRow(_ window: PlanSegment, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Window \(String(number))")
                .font(.body.weight(.semibold))
            Text("\(settings.length(window.length)) wide, \(settings.length(window.height)) high")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let bottom = window.bottom {
                Text("Bottom edge \(settings.length(bottom)) above the floor")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func makePDF(_ room: RoomRecord) -> URL? {
        let safeName = room.name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(String(localized: "\(safeName) floor plan") + ".pdf")
        var details = [room.date.formatted(date: .long, time: .shortened)]
        if let estimate = room.plan.areaEstimate {
            let title = estimate.isExact ? String(localized: "Floor area") : String(localized: "Floor area (rough)")
            details.append("\(title): \(settings.bothAreas(estimate.value))")
        }
        if let ceiling = room.plan.ceilingHeight {
            details.append(String(localized: "Ceiling height") + ": " + settings.bothLengths(ceiling))
        }
        do {
            try FloorPlanPDF.write(plan: room.plan, title: room.name, details: details, formatLength: settings.length, to: url)
            return url
        } catch {
            return nil
        }
    }
}
