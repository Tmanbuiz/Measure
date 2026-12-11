import SwiftUI

#if canImport(RoomPlan)
import RoomPlan
import simd
#endif

enum RoomScanSupport {
    /// Room scanning needs Apple's RoomPlan, which runs on iPhones and iPads with LiDAR.
    static var isSupported: Bool {
        #if canImport(RoomPlan)
        return RoomCaptureSession.isSupported
        #else
        return false
        #endif
    }
}

#if canImport(RoomPlan)

/// Apple's guided room scanner, full screen, with Cancel, Done and Save.
struct RoomScanView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = RoomScanController()
    @State private var askName = false
    @State private var name = ""

    var body: some View {
        ZStack {
            RoomCaptureContainer(controller: controller)
                .ignoresSafeArea()
            VStack {
                HStack {
                    Button("Cancel") {
                        controller.stop()
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    if controller.result != nil {
                        Button("Save") {
                            name = String(localized: "Room \(String(store.rooms.count + 1))")
                            askName = true
                        }
                        .buttonStyle(.borderedProminent)
                    } else if controller.isScanning {
                        Button("Done") { controller.stop() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        ProgressView()
                            .padding(10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding()
                Spacer()
                if let message = controller.errorMessage {
                    Text(message)
                        .font(.callout)
                        .padding(12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding()
                }
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .alert("Name this room", isPresented: $askName) {
            TextField("Name, such as Living room", text: $name)
            Button("Save") { save() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func save() {
        guard let room = controller.result else { return }
        let id = UUID()
        let fileName = id.uuidString + ".usdz"
        var modelFile: String? = nil
        do {
            try room.export(to: store.modelURL(fileName))
            modelFile = fileName
        } catch {
            modelFile = nil
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = RoomRecord(id: id, name: trimmed.isEmpty ? String(localized: "Room") : trimmed, plan: RoomPlanConverter.plan(from: room),
                                modelFile: modelFile)
        if store.add(room: record) {
            settings.success()
            dismiss()
        }
    }
}

final class RoomScanController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    let captureView: RoomCaptureView
    @Published private(set) var isScanning = false
    @Published private(set) var result: CapturedRoom?
    @Published private(set) var errorMessage: String?

    override init() {
        captureView = RoomCaptureView(frame: .zero)
        super.init()
        captureView.delegate = self
    }

    // RoomCaptureViewDelegate requires NSCoding; this controller is never archived.
    required init?(coder: NSCoder) {
        return nil
    }

    func encode(with coder: NSCoder) {}

    func start() {
        guard !isScanning, result == nil else { return }
        captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        isScanning = true
    }

    func stop() {
        guard isScanning else { return }
        captureView.captureSession.stop()
        isScanning = false
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if let error {
            DispatchQueue.main.async { self.errorMessage = error.localizedDescription }
        }
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            if let error { self.errorMessage = error.localizedDescription }
            self.result = processedResult
        }
    }
}

struct RoomCaptureContainer: UIViewRepresentable {
    let controller: RoomScanController

    func makeUIView(context: Context) -> RoomCaptureView {
        controller.captureView
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

/// Turns Apple's scan result into the app's own floor plan, seen from above.
enum RoomPlanConverter {
    static func plan(from room: CapturedRoom) -> FloorPlan {
        let floor = floorHeight(of: room)
        var segments: [PlanSegment] = []
        segments += room.walls.map { segment(from: $0, kind: .wall, floor: nil) }
        segments += room.doors.map { segment(from: $0, kind: .door, floor: floor) }
        segments += room.windows.map { segment(from: $0, kind: .window, floor: floor) }
        segments += room.openings.map { segment(from: $0, kind: .opening, floor: floor) }

        let objects = room.objects.map { object -> PlanObject in
            let t = object.transform
            let axis = Vec2(Double(t.columns.0.x), Double(t.columns.0.z))
            return PlanObject(id: object.identifier, name: displayName(String(describing: object.category)),
                              center: Vec2(Double(t.columns.3.x), Double(t.columns.3.z)),
                              size: Vec2(Double(object.dimensions.x), Double(object.dimensions.z)),
                              rotation: atan2(axis.y, axis.x))
        }

        let floorArea = room.floors.reduce(0.0) { total, floor in
            total + Geometry.polygonArea(floor.polygonCorners.map { Vec3(Double($0.x), Double($0.y), Double($0.z)) })
        }
        let heights = room.walls.map { Double($0.dimensions.y) }
        let ceiling = heights.isEmpty ? nil : heights.reduce(0, +) / Double(heights.count)
        return FloorPlan(segments: segments, objects: objects, floorArea: floorArea > 0 ? floorArea : nil, ceilingHeight: ceiling)
    }

    private static func segment(from surface: CapturedRoom.Surface, kind: PlanSegment.Kind, floor: Double?) -> PlanSegment {
        let t = surface.transform
        let height = Double(surface.dimensions.y)
        // The scan's heights are measured from where it started, so subtract the floor's height.
        let bottom = floor.map { max(0, Double(t.columns.3.y) - height / 2 - $0) }
        return PlanBuilder.segment(center: Vec2(Double(t.columns.3.x), Double(t.columns.3.z)),
                                   direction: Vec2(Double(t.columns.0.x), Double(t.columns.0.z)),
                                   length: Double(surface.dimensions.x), kind: kind,
                                   height: height, bottom: bottom, id: surface.identifier)
    }

    /// Height of the floor in the scan's coordinates: from the floor surface, or the bottom of the walls.
    private static func floorHeight(of room: CapturedRoom) -> Double? {
        if let floor = room.floors.first {
            return Double(floor.transform.columns.3.y)
        }
        let wallBottoms = room.walls.map { Double($0.transform.columns.3.y) - Double($0.dimensions.y) / 2 }
        return wallBottoms.min()
    }

    /// "washerDryer" → "Washer dryer".
    static func displayName(_ raw: String) -> String {
        var words = ""
        for character in raw {
            if character.isUppercase, !words.isEmpty {
                words.append(" ")
                words.append(Character(character.lowercased()))
            } else {
                words.append(character)
            }
        }
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

#else

struct RoomScanView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Room scanning isn't available", systemImage: "camera.metering.unknown",
                                   description: Text("It needs an iPhone or iPad with LiDAR."))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
    }
}

#endif
