import ARKit
import RealityKit
import SwiftUI
import UIKit

enum MeasureMode: String, CaseIterable, Identifiable {
    case distance
    case height
    case area

    var id: String { rawValue }

    var title: String {
        switch self {
        case .distance: return "Distance"
        case .height: return "Height"
        case .area: return "Area"
        }
    }

    var symbol: String {
        switch self {
        case .distance: return "ruler"
        case .height: return "arrow.up.and.down"
        case .area: return "square.dashed"
        }
    }
}

/// How much to trust the reading under the crosshair.
enum ReadingQuality {
    case noSurface
    case poor
    case fair
    case good

    var color: Color {
        switch self {
        case .noSurface: return .white
        case .poor: return .red
        case .fair: return .yellow
        case .good: return .green
        }
    }

    var title: String {
        switch self {
        case .noSurface: return "No surface"
        case .poor: return "Rough"
        case .fair: return "OK"
        case .good: return "Precise"
        }
    }
}

/// A finished measurement in the current camera session.
struct CompletedMeasurement: Identifiable {
    let id: Int
    let kind: MeasurementKind
    /// Distance: start and end. Height: top, then the spot on the floor below it. Area: the corners.
    let points: [Vec3]
    let floorY: Double?

    var value: Double {
        switch kind {
        case .distance: return points[0].distance(to: points[1])
        case .height: return points[0].y - points[1].y
        case .area: return Geometry.polygonArea(points)
        }
    }

    var segment: SegmentInfo? {
        kind == .distance ? SegmentInfo(from: points[0], to: points[1]) : nil
    }

    var perimeter: Double? {
        kind == .area ? Geometry.perimeter(points) : nil
    }

    /// Height of the lower end of a line above the floor.
    var aboveFloor: Double? {
        guard kind == .distance, let floorY else { return nil }
        return max(0, min(points[0].y, points[1].y) - floorY)
    }

    var labelAnchor: Vec3 {
        switch kind {
        case .distance, .height: return (points[0] + points[1]) / 2
        case .area: return Geometry.centroid(points)
        }
    }

    func record(title: String, photoFile: String?) -> MeasurementRecord {
        MeasurementRecord(title: title, kind: kind, value: value, horizontal: segment?.horizontal,
                          vertical: segment.map { abs($0.vertical) }, angleFromLevel: segment?.angleFromLevel,
                          aboveFloor: aboveFloor, perimeter: perimeter, photoFile: photoFile)
    }
}

/// What the reading card shows: the live reading while measuring, or the last result.
struct CurrentReading {
    var caption: String
    var value: Double
    var isArea: Bool
    var segment: SegmentInfo?
    var aboveFloor: Double?
    var perimeter: Double?
}

struct ScreenLabel: Identifiable {
    let id: Int
    let text: String
    let position: CGPoint
}

/// Runs the camera session and turns what the LiDAR sensor and camera see into measurements.
///
/// Accuracy comes from three things: the LiDAR depth map is sampled around the crosshair (median of
/// the confident pixels, not one noisy pixel), the last few readings are averaged with outliers
/// dropped, and points are placed only on surfaces the sensor actually sees. Phones without LiDAR
/// fall back to ARKit's plane raycasts.
final class ARMeasureEngine: NSObject, ObservableObject, ARSessionDelegate {
    let arView: ARView
    let isSupported: Bool
    let hasLiDAR: Bool

    @Published var mode: MeasureMode = .distance {
        didSet {
            if oldValue != mode { clearProgress() }
        }
    }
    @Published private(set) var livePoint: Vec3?
    @Published private(set) var quality: ReadingQuality = .noSurface
    @Published private(set) var trackingMessage: String?
    @Published private(set) var inProgress: [Vec3] = []
    @Published private(set) var completed: [CompletedMeasurement] = []
    @Published private(set) var labels: [ScreenLabel] = []
    @Published private(set) var floorY: Double?
    @Published private(set) var snapsToStart = false
    @Published private(set) var surfaceDistance: Double?

    /// How lengths and areas are written on the labels in the camera view.
    var formatLength: (Double) -> String = { LengthFormat.metric($0) }
    var formatArea: (Double) -> String = { LengthFormat.area($0, system: .metric) }

    private var stabilizer = PointStabilizer(capacity: 10)
    /// The newest steady point, updated every processed frame. `livePoint` is the copy the screen shows.
    private var latestPoint: Vec3?
    private let worldAnchor = AnchorEntity(world: SIMD3<Float>(0, 0, 0))
    private let progressRoot = Entity()
    private let unitBox: MeshResource
    private let markerMesh: MeshResource
    private let previewLine: ModelEntity
    private var completedEntities: [Int: Entity] = [:]
    private var floorPlanes: [UUID: Float] = [:]
    private var lastFrameTime: TimeInterval = 0
    private var lastPublishTime: TimeInterval = 0
    private var nextID = 1
    private var running = false

    override init() {
        let supported = ARWorldTrackingConfiguration.isSupported
        isSupported = supported
        hasLiDAR = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
        arView = ARView(frame: .zero, cameraMode: supported ? .ar : .nonAR, automaticallyConfigureSession: false)
        let box = MeshResource.generateBox(size: 1)
        unitBox = box
        markerMesh = MeshResource.generateSphere(radius: 0.005)
        previewLine = ModelEntity(mesh: box, materials: [UnlitMaterial(color: Theme.line)])
        super.init()
        arView.session.delegate = self
        arView.renderOptions.insert(.disableMotionBlur)
        arView.renderOptions.insert(.disableDepthOfField)
        arView.scene.addAnchor(worldAnchor)
        worldAnchor.addChild(progressRoot)
        worldAnchor.addChild(previewLine)
        previewLine.isEnabled = false
        if supported {
            addCoachingOverlay()
        }
    }

    // MARK: Session

    func start() {
        guard isSupported, !running else { return }
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            configuration.frameSemantics.insert(.sceneDepth)
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
        }
        arView.session.run(configuration)
        running = true
    }

    func pause() {
        guard running else { return }
        arView.session.pause()
        running = false
    }

    // MARK: Placing points

    /// Places a point at the crosshair. Returns false when there's nothing to place it on.
    @discardableResult
    func addPoint() -> Bool {
        guard let point = latestPoint ?? livePoint else { return false }
        switch mode {
        case .distance:
            if let first = inProgress.first {
                finish(kind: .distance, points: [first, point])
            } else {
                inProgress = [point]
                rebuildProgress()
            }
        case .height:
            guard let floorY else { return false }
            finish(kind: .height, points: [point, point.withY(floorY)])
        case .area:
            if snapsToStart, inProgress.count >= 3 {
                finish(kind: .area, points: inProgress)
            } else {
                inProgress.append(point)
                rebuildProgress()
            }
        }
        return true
    }

    /// Joins the last corner back to the first and measures the area.
    func closeArea() {
        guard mode == .area, inProgress.count >= 3 else { return }
        finish(kind: .area, points: inProgress)
    }

    func undo() {
        if !inProgress.isEmpty {
            inProgress.removeLast()
            rebuildProgress()
        } else if let last = completed.popLast() {
            completedEntities[last.id]?.removeFromParent()
            completedEntities[last.id] = nil
        }
        refreshLabels()
    }

    func clearAll() {
        clearProgress()
        for entity in completedEntities.values {
            entity.removeFromParent()
        }
        completedEntities.removeAll()
        completed.removeAll()
        labels = []
    }

    var lastValue: Double? { completed.last?.value }

    var canUndo: Bool { !inProgress.isEmpty || !completed.isEmpty }

    func snapshot(_ completion: @escaping (UIImage?) -> Void) {
        arView.snapshot(saveToHDR: false) { image in
            DispatchQueue.main.async { completion(image) }
        }
    }

    // MARK: What to show

    var guidance: String {
        if let trackingMessage { return trackingMessage }
        guard livePoint != nil else { return "Point the dot at a surface." }
        if let surfaceDistance, surfaceDistance > 4 {
            return "Move closer for a more precise reading."
        }
        switch mode {
        case .distance:
            return inProgress.isEmpty ? "Aim at the start and tap +." : "Aim at the end and tap +."
        case .height:
            return floorY == nil ? "Show the floor to the camera for a moment." : "Aim at the top and tap +."
        case .area:
            if inProgress.count < 3 { return "Tap + at each corner." }
            return snapsToStart ? "Tap + to close the shape." : "Tap + for the next corner, or ✓ to close."
        }
    }

    var currentReading: CurrentReading? {
        switch mode {
        case .distance:
            if let first = inProgress.first, let live = livePoint {
                let info = SegmentInfo(from: first, to: live)
                let above = floorY.map { max(0, min(first.y, live.y) - $0) }
                return CurrentReading(caption: "Distance", value: info.length, isArea: false, segment: info, aboveFloor: above)
            }
        case .height:
            if let live = livePoint, let floorY {
                return CurrentReading(caption: "Height from floor", value: max(0, live.y - floorY), isArea: false)
            }
        case .area:
            if inProgress.count >= 2, let live = livePoint {
                let corners = snapsToStart ? inProgress : inProgress + [live]
                return CurrentReading(caption: "Area", value: Geometry.polygonArea(corners), isArea: true,
                                      perimeter: Geometry.perimeter(corners))
            }
        }
        guard let last = completed.last else { return nil }
        return CurrentReading(caption: last.kind.title, value: last.value, isArea: last.kind == .area,
                              segment: last.segment, aboveFloor: last.aboveFloor, perimeter: last.perimeter)
    }

    // MARK: ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let time = frame.timestamp
        guard time - lastFrameTime >= 1.0 / 30.0 else { return }
        lastFrameTime = time

        let size = arView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)

        var reading: (point: Vec3, quality: ReadingQuality)?
        if case .normal = frame.camera.trackingState {
            reading = depthReading(frame: frame, at: center, viewSize: size) ?? raycastReading(at: center)
        }
        if let reading {
            stabilizer.add(reading.point)
        } else {
            stabilizer.reset()
        }

        var point = stabilizer.stablePoint()
        var snapping = false
        if mode == .area, inProgress.count >= 3, let current = point, let first = inProgress.first, isClose(current, first) {
            point = first
            snapping = true
        }
        let camera = frame.camera.transform.columns.3
        let distance = point.map { $0.distance(to: Vec3(Double(camera.x), Double(camera.y), Double(camera.z))) }

        var newQuality: ReadingQuality = reading?.quality ?? .noSurface
        if newQuality == .good, !stabilizer.isSteady() { newQuality = .fair }
        if let distance, distance > 4, newQuality == .good { newQuality = .fair }

        latestPoint = point
        updatePreview()

        guard time - lastPublishTime >= 1.0 / 15.0 else { return }
        lastPublishTime = time
        livePoint = point
        let message = trackingText(frame.camera.trackingState)
        if message != trackingMessage { trackingMessage = message }
        if newQuality != quality { quality = newQuality }
        if snapping != snapsToStart { snapsToStart = snapping }
        surfaceDistance = distance
        refreshLabels()
    }

    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        trackFloor(anchors)
    }

    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        trackFloor(anchors)
    }

    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        for anchor in anchors {
            floorPlanes[anchor.identifier] = nil
        }
        refreshFloor()
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        trackingMessage = error.localizedDescription
        running = false
    }

    func sessionWasInterrupted(_ session: ARSession) {
        trackingMessage = "Paused. Come back to this screen to keep measuring."
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        trackingMessage = nil
    }

    // MARK: Readings

    /// Reads the LiDAR depth around a point on screen and turns it into a point in the room.
    private func depthReading(frame: ARFrame, at viewPoint: CGPoint, viewSize: CGSize) -> (point: Vec3, quality: ReadingQuality)? {
        guard let depth = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let orientation = arView.window?.windowScene?.interfaceOrientation ?? .portrait
        let toImage = frame.displayTransform(for: orientation, viewportSize: viewSize).inverted()
        let normalized = CGPoint(x: viewPoint.x / viewSize.width, y: viewPoint.y / viewSize.height).applying(toImage)
        guard normalized.x >= 0, normalized.x <= 1, normalized.y >= 0, normalized.y <= 1 else { return nil }

        let depthMap = depth.depthMap
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }
        guard let depthBase = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        let depthRowBytes = CVPixelBufferGetBytesPerRow(depthMap)

        let confidenceMap = depth.confidenceMap
        if let confidenceMap { CVPixelBufferLockBaseAddress(confidenceMap, .readOnly) }
        defer {
            if let confidenceMap { CVPixelBufferUnlockBaseAddress(confidenceMap, .readOnly) }
        }
        let confidenceBase = confidenceMap.flatMap { CVPixelBufferGetBaseAddress($0) }
        let confidenceRowBytes = confidenceMap.map { CVPixelBufferGetBytesPerRow($0) } ?? 0

        let centreX = min(max(Int(normalized.x * CGFloat(width)), 0), width - 1)
        let centreY = min(max(Int(normalized.y * CGFloat(height)), 0), height - 1)
        let radius = 2
        var depths: [Float] = []
        var confident = 0
        for y in max(0, centreY - radius)...min(height - 1, centreY + radius) {
            let row = depthBase.advanced(by: y * depthRowBytes).assumingMemoryBound(to: Float32.self)
            for x in max(0, centreX - radius)...min(width - 1, centreX + radius) {
                let value = row[x]
                guard value.isFinite, value > 0.05 else { continue }
                var level: UInt8 = 2
                if let confidenceBase {
                    level = confidenceBase.advanced(by: y * confidenceRowBytes).assumingMemoryBound(to: UInt8.self)[x]
                }
                // 0 low, 1 medium, 2 high (ARConfidenceLevel).
                guard level >= 1 else { continue }
                depths.append(value)
                if level >= 2 { confident += 1 }
            }
        }
        guard depths.count >= 5 else { return nil }
        depths.sort()
        let d = depths[depths.count / 2]

        // Turn the pixel and its depth into a point in front of the camera, then into room coordinates.
        let image = frame.camera.imageResolution
        let u = Float(normalized.x * image.width)
        let v = Float(normalized.y * image.height)
        let intrinsics = frame.camera.intrinsics
        let fx = intrinsics[0][0]
        let fy = intrinsics[1][1]
        let cx = intrinsics[2][0]
        let cy = intrinsics[2][1]
        let local = SIMD4<Float>((u - cx) * d / fx, -(v - cy) * d / fy, -d, 1)
        let world = frame.camera.transform * local

        let quality: ReadingQuality
        if confident >= 15, d <= 3.5 {
            quality = .good
        } else if d <= 5 {
            quality = .fair
        } else {
            quality = .poor
        }
        return (Vec3(Double(world.x), Double(world.y), Double(world.z)), quality)
    }

    /// Falls back to ARKit's detected and estimated surfaces.
    private func raycastReading(at point: CGPoint) -> (point: Vec3, quality: ReadingQuality)? {
        if let hit = arView.raycast(from: point, allowing: .existingPlaneGeometry, alignment: .any).first {
            return (vector(hit.worldTransform.columns.3), .fair)
        }
        if let hit = arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first {
            return (vector(hit.worldTransform.columns.3), .poor)
        }
        return nil
    }

    private func trackFloor(_ anchors: [ARAnchor]) {
        var changed = false
        for anchor in anchors {
            guard let plane = anchor as? ARPlaneAnchor, plane.alignment == .horizontal else { continue }
            var isFloor = true
            if ARPlaneAnchor.isClassificationSupported {
                if case .floor = plane.classification {
                    isFloor = true
                } else {
                    isFloor = false
                }
            }
            if isFloor {
                floorPlanes[plane.identifier] = plane.transform.columns.3.y
                changed = true
            }
        }
        if changed { refreshFloor() }
    }

    private func refreshFloor() {
        let lowest = floorPlanes.values.min().map { Double($0) }
        if lowest != floorY { floorY = lowest }
    }

    private func trackingText(_ state: ARCamera.TrackingState) -> String? {
        switch state {
        case .normal:
            return nil
        case .notAvailable:
            return "Camera tracking isn't available right now."
        case .limited(let reason):
            switch reason {
            case .initializing: return "Move your iPhone slowly to get started."
            case .excessiveMotion: return "Slow down a little."
            case .insufficientFeatures: return "Point at something with more detail or more light."
            case .relocalizing: return "Getting back on track…"
            @unknown default: return "Move your iPhone slowly."
            }
        }
    }

    // MARK: Drawing

    private func finish(kind: MeasurementKind, points: [Vec3]) {
        guard points.count >= 2 else { return }
        let measurement = CompletedMeasurement(id: nextID, kind: kind, points: points, floorY: floorY)
        nextID += 1
        let group = Entity()
        for point in points {
            addMarker(point, in: group)
        }
        for index in 1..<points.count {
            addLine(from: points[index - 1], to: points[index], in: group)
        }
        if kind == .area, points.count >= 3, let first = points.first, let last = points.last {
            addLine(from: last, to: first, in: group)
        }
        worldAnchor.addChild(group)
        completedEntities[measurement.id] = group
        completed.append(measurement)
        clearProgress()
        refreshLabels()
    }

    private func clearProgress() {
        inProgress.removeAll()
        rebuildProgress()
        previewLine.isEnabled = false
    }

    private func rebuildProgress() {
        for child in Array(progressRoot.children) {
            child.removeFromParent()
        }
        for (index, point) in inProgress.enumerated() {
            addMarker(point, in: progressRoot)
            if index > 0 {
                addLine(from: inProgress[index - 1], to: point, in: progressRoot)
            }
        }
    }

    private func updatePreview() {
        guard let live = latestPoint else {
            previewLine.isEnabled = false
            return
        }
        switch mode {
        case .distance, .area:
            if let last = inProgress.last {
                place(previewLine, from: float3(last), to: float3(live))
                previewLine.isEnabled = true
            } else {
                previewLine.isEnabled = false
            }
        case .height:
            if let floorY, live.y - floorY > 0.01 {
                place(previewLine, from: float3(live), to: float3(live.withY(floorY)))
                previewLine.isEnabled = true
            } else {
                previewLine.isEnabled = false
            }
        }
    }

    private func refreshLabels() {
        var result: [ScreenLabel] = []
        for measurement in completed {
            if let position = screenPosition(of: measurement.labelAnchor) {
                let text = measurement.kind == .area ? formatArea(measurement.value) : formatLength(measurement.value)
                result.append(ScreenLabel(id: measurement.id, text: text, position: position))
            }
        }
        if mode == .distance, let first = inProgress.first, let live = livePoint,
           let position = screenPosition(of: (first + live) / 2) {
            result.append(ScreenLabel(id: 0, text: formatLength(first.distance(to: live)), position: position))
        }
        labels = result
    }

    /// Where a point in the room appears on screen, or nil when it's behind the camera or far off screen.
    private func screenPosition(of point: Vec3) -> CGPoint? {
        if let camera = arView.session.currentFrame?.camera.transform {
            let forward = -SIMD3<Float>(camera.columns.2.x, camera.columns.2.y, camera.columns.2.z)
            let toPoint = float3(point) - SIMD3<Float>(camera.columns.3.x, camera.columns.3.y, camera.columns.3.z)
            if simd_dot(forward, toPoint) <= 0.05 { return nil }
        }
        guard let position = arView.project(float3(point)) else { return nil }
        guard arView.bounds.insetBy(dx: -40, dy: -40).contains(position) else { return nil }
        return position
    }

    private func isClose(_ a: Vec3, _ b: Vec3) -> Bool {
        if a.distance(to: b) < 0.03 { return true }
        guard let pa = screenPosition(of: a), let pb = screenPosition(of: b) else { return false }
        return hypot(pa.x - pb.x, pa.y - pb.y) < 28
    }

    private func addMarker(_ point: Vec3, in parent: Entity) {
        let marker = ModelEntity(mesh: markerMesh, materials: [UnlitMaterial(color: .white)])
        marker.position = float3(point)
        parent.addChild(marker)
    }

    private func addLine(from a: Vec3, to b: Vec3, in parent: Entity) {
        let line = ModelEntity(mesh: unitBox, materials: [UnlitMaterial(color: Theme.line)])
        place(line, from: float3(a), to: float3(b))
        parent.addChild(line)
    }

    /// Stretches the unit box between two points as a thin line.
    private func place(_ entity: ModelEntity, from a: SIMD3<Float>, to b: SIMD3<Float>, thickness: Float = 0.0025) {
        let delta = b - a
        let length = simd_length(delta)
        entity.position = (a + b) / 2
        entity.scale = SIMD3<Float>(thickness, thickness, max(length, 0.0001))
        if length > 0.0001 {
            entity.orientation = simd_quatf(from: SIMD3<Float>(0, 0, 1), to: delta / length)
        }
    }

    private func addCoachingOverlay() {
        let overlay = ARCoachingOverlayView()
        overlay.session = arView.session
        overlay.goal = .anyPlane
        overlay.activatesAutomatically = true
        overlay.translatesAutoresizingMaskIntoConstraints = false
        arView.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: arView.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: arView.bottomAnchor),
            overlay.leadingAnchor.constraint(equalTo: arView.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: arView.trailingAnchor)
        ])
    }

    private func vector(_ v: SIMD4<Float>) -> Vec3 {
        Vec3(Double(v.x), Double(v.y), Double(v.z))
    }

    private func float3(_ v: Vec3) -> SIMD3<Float> {
        SIMD3<Float>(Float(v.x), Float(v.y), Float(v.z))
    }
}

struct ARViewContainer: UIViewRepresentable {
    let engine: ARMeasureEngine

    func makeUIView(context: Context) -> ARView {
        engine.arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}
