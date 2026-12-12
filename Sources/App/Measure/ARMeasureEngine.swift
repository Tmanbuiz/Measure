import ARKit
import CoreImage
import RealityKit
import SwiftUI
import UIKit

enum MeasureMode: String, CaseIterable, Identifiable {
    case distance
    case height
    case area
    case fit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .distance: return String(localized: "Distance")
        case .height: return String(localized: "Height")
        case .area: return String(localized: "Area")
        case .fit: return String(localized: "Fit")
        }
    }

    var symbol: String {
        switch self {
        case .distance: return "ruler"
        case .height: return "arrow.up.and.down"
        case .area: return "square.dashed"
        case .fit: return "shippingbox"
        }
    }

    /// Modes where readings can be repeated and averaged.
    var canRepeat: Bool { self == .distance || self == .height }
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
        case .noSurface: return String(localized: "No surface")
        case .poor: return String(localized: "Rough")
        case .fair: return String(localized: "OK")
        case .good: return String(localized: "Stable")
        }
    }
}

extension MeasurementKind {
    var localizedTitle: String {
        switch self {
        case .distance: return String(localized: "Distance")
        case .height: return String(localized: "Height")
        case .area: return String(localized: "Area")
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
    /// Readings of the same thing that are averaged together share a group.
    let group: Int?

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
}

/// What the reading card shows: the live reading while measuring, or the last result.
struct CurrentReading {
    var caption: String
    var value: Double
    var isArea: Bool
    var segment: SegmentInfo?
    var aboveFloor: Double?
    var perimeter: Double?
    /// For averaged readings: how many so far, and the ± between them.
    var samples: Int?
    var plusMinus: Double?
}

struct ScreenLabel: Identifiable {
    let id: Int
    let text: String
    let position: CGPoint
}

/// Runs the camera session and turns what the LiDAR sensor and camera see into measurements.
///
/// Accuracy comes from four things: the crosshair snaps onto straight edges and corners found in the
/// camera image; the LiDAR depth map is sampled around that spot (median of the confident pixels, not
/// one noisy pixel); the last few readings are averaged with outliers dropped; and points are placed
/// only on surfaces the sensor actually sees. Phones without LiDAR fall back to ARKit's plane raycasts.
final class ARMeasureEngine: NSObject, ObservableObject, ARSessionDelegate {
    static let repeatTarget = 3

    let arView: ARView
    let isSupported: Bool
    let hasLiDAR: Bool

    @Published var mode: MeasureMode = .distance {
        didSet {
            guard oldValue != mode else { return }
            clearProgress()
            snapKind = .none
            snapScreenPoint = nil
            loupeImage = nil
            fitRoot.isEnabled = mode == .fit && fitPosition != nil
            refreshLabels()
        }
    }
    @Published var snapEnabled = true
    @Published var loupeEnabled = true {
        didSet { if !loupeEnabled { loupeImage = nil } }
    }
    @Published var repeatEnabled = false {
        didSet { openGroup = nil }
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
    @Published private(set) var snapKind: SnapKind = .none
    /// Where the crosshair snapped to on screen, when it snapped.
    @Published private(set) var snapScreenPoint: CGPoint?
    /// Zoomed view of the camera around the crosshair.
    @Published private(set) var loupeImage: UIImage?

    // "Will it fit?": a life-size box, width × height × depth in metres.
    @Published private(set) var fitSize = Vec3(2.10, 0.85, 0.90)
    @Published private(set) var fitName = String(localized: "Sofa, 3 seats")
    @Published private(set) var fitPlaced = false
    @Published private(set) var fitYaw: Double = 0

    /// How lengths and areas are written on the labels in the camera view.
    var formatLength: (Double) -> String = { LengthFormat.metric($0) }
    var formatArea: (Double) -> String = { LengthFormat.area($0, system: .metric) }
    /// How lengths and areas are read out by VoiceOver.
    var speakLength: (Double) -> String = { LengthFormat.metric($0) }
    var speakArea: (Double) -> String = { LengthFormat.area($0, system: .metric) }

    private var stabilizer = PointStabilizer(capacity: 10)
    /// The newest steady point, updated every processed frame. `livePoint` is the copy the screen shows.
    private var latestPoint: Vec3?
    private let worldAnchor = AnchorEntity(world: SIMD3<Float>(0, 0, 0))
    private let progressRoot = Entity()
    private let fitRoot = Entity()
    private let unitBox: MeshResource
    private let markerMesh: MeshResource
    private let previewLine: ModelEntity
    private var completedEntities: [Int: Entity] = [:]
    private var floorPlanes: [UUID: Float] = [:]
    private var fitPosition: Vec3?
    private var openGroup: Int?
    private var nextGroup = 1
    private var lastFrameTime: TimeInterval = 0
    private var lastPublishTime: TimeInterval = 0
    private var lastLoupeTime: TimeInterval = 0
    private var nextID = 1
    private var running = false
    private let imageContext = CIContext(options: [.cacheIntermediates: false])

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
        // ARSession callbacks mutate SwiftUI state; process those callbacks on the main queue.
        arView.session.delegate = self
        arView.session.delegateQueue = .main
        arView.renderOptions.insert(.disableMotionBlur)
        arView.renderOptions.insert(.disableDepthOfField)
        arView.scene.addAnchor(worldAnchor)
        worldAnchor.addChild(progressRoot)
        worldAnchor.addChild(previewLine)
        worldAnchor.addChild(fitRoot)
        previewLine.isEnabled = false
        fitRoot.isEnabled = false
        rebuildFitBox()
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
        if mode == .fit {
            return toggleFitPlacement()
        }
        guard let point = latestPoint ?? livePoint else { return false }
        switch mode {
        case .distance:
            if let first = inProgress.first {
                finish(kind: .distance, points: [first, point])
            } else {
                inProgress = [point]
                rebuildProgress()
                announce(String(localized: "Start point placed. Now aim at the end."))
            }
        case .height:
            guard let floorY, point.y > floorY + 0.005 else { return false }
            finish(kind: .height, points: [point, point.withY(floorY)])
        case .area:
            if snapsToStart, inProgress.count >= 3 {
                finish(kind: .area, points: inProgress)
            } else {
                inProgress.append(point)
                rebuildProgress()
                announce(String(localized: "Corner \(String(inProgress.count)) placed."))
            }
        case .fit:
            break
        }
        return true
    }

    /// Joins the last corner back to the first and measures the area.
    func closeArea() {
        guard mode == .area, inProgress.count >= 3 else { return }
        finish(kind: .area, points: inProgress)
    }

    func undo() {
        if mode == .fit {
            fitPlaced = false
            return
        }
        if !inProgress.isEmpty {
            inProgress.removeLast()
            rebuildProgress()
        } else if let last = completed.popLast() {
            completedEntities[last.id]?.removeFromParent()
            completedEntities[last.id] = nil
            if let group = completed.last?.group, groupValues(group).count < Self.repeatTarget, repeatEnabled {
                openGroup = group
            } else {
                openGroup = nil
            }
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
        openGroup = nil
        if mode == .fit {
            fitPlaced = false
            fitPosition = nil
            fitRoot.isEnabled = false
        }
        labels = []
    }

    var lastValue: Double? {
        guard let last = completed.last else { return nil }
        if let group = last.group, let summary = RepeatSummary(groupValues(group)) {
            return summary.mean
        }
        return last.value
    }

    var canUndo: Bool {
        mode == .fit ? fitPlaced : (!inProgress.isEmpty || !completed.isEmpty)
    }

    /// The last finished measurement as a record to save, averaged when it was repeated.
    func lastRecord(title: String, photoFile: String?) -> MeasurementRecord? {
        guard let last = completed.last else { return nil }
        let readings = last.group.map { group in completed.filter { $0.group == group } } ?? [last]
        func mean(_ numbers: [Double?]) -> Double? {
            let values = numbers.compactMap { $0 }
            return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        let summary = readings.count > 1 ? RepeatSummary(readings.map { $0.value }) : nil
        return MeasurementRecord(title: title, kind: last.kind, value: summary?.mean ?? last.value,
                                 horizontal: mean(readings.map { $0.segment?.horizontal }),
                                 vertical: mean(readings.map { $0.segment.map { abs($0.vertical) } }),
                                 angleFromLevel: mean(readings.map { $0.segment?.angleFromLevel }),
                                 aboveFloor: mean(readings.map { $0.aboveFloor }),
                                 perimeter: mean(readings.map { $0.perimeter }), photoFile: photoFile,
                                 samples: summary?.count, spread: summary?.plusMinus)
    }

    // MARK: Will it fit?

    func setFitBox(name: String, size: Vec3) {
        fitName = name
        fitSize = size
        rebuildFitBox()
        refreshLabels()
    }

    func rotateFit(by degrees: Double) {
        var yaw = (fitYaw + degrees).truncatingRemainder(dividingBy: 360)
        if yaw < 0 { yaw += 360 }
        fitYaw = yaw
        updateFitTransform()
        refreshLabels()
    }

    /// Drops the box where it is, or picks it up again to move it.
    @discardableResult
    private func toggleFitPlacement() -> Bool {
        if fitPlaced {
            fitPlaced = false
            announce(String(localized: "Box picked up. Aim where you want it."))
            return true
        }
        guard fitPosition != nil else { return false }
        fitPlaced = true
        announce(String(localized: "Box placed."))
        return true
    }

    // MARK: Photos

    func snapshot(_ completion: @escaping (UIImage?) -> Void) {
        arView.snapshot(saveToHDR: false) { image in
            DispatchQueue.main.async { completion(image) }
        }
    }

    /// A photo of the camera view with the measurement labels drawn on it.
    func annotatedSnapshot(_ completion: @escaping (UIImage?) -> Void) {
        refreshLabels()
        let labels = self.labels
        let viewSize = arView.bounds.size
        arView.snapshot(saveToHDR: false) { image in
            let annotated = image.map { PhotoAnnotator.annotate($0, labels: labels, viewSize: viewSize) }
            DispatchQueue.main.async { completion(annotated) }
        }
    }

    // MARK: What to show

    var guidance: String {
        if let trackingMessage { return trackingMessage }
        if mode == .fit {
            if fitPlaced { return String(localized: "Walk around to check it fits. Tap Move to pick it up.") }
            return (latestPoint == nil || floorY == nil) ? String(localized: "Point at the floor until it is detected.")
                : String(localized: "Aim where the box should go, then tap Place.")
        }
        guard livePoint != nil else { return String(localized: "Point the dot at a surface.") }
        if let surfaceDistance, surfaceDistance > 4 {
            return String(localized: "Move closer for a more precise reading.")
        }
        if repeatEnabled, inProgress.isEmpty, let group = openGroup {
            let done = groupValues(group).count
            if done < Self.repeatTarget {
                return String(localized: "Measure the same thing again (\(String(done + 1)) of \(String(Self.repeatTarget))).")
            }
        }
        switch mode {
        case .distance:
            return inProgress.isEmpty ? String(localized: "Aim at the start and tap +.") : String(localized: "Aim at the end and tap +.")
        case .height:
            return floorY == nil ? String(localized: "Show the floor to the camera for a moment.")
                : String(localized: "Aim at the top and tap +.")
        case .area:
            if inProgress.count < 3 { return String(localized: "Tap + at each corner.") }
            return snapsToStart ? String(localized: "Tap + to close the shape.")
                : String(localized: "Tap + for the next corner, or ✓ to close.")
        case .fit:
            return ""
        }
    }

    var currentReading: CurrentReading? {
        switch mode {
        case .distance:
            if let first = inProgress.first, let live = livePoint {
                let info = SegmentInfo(from: first, to: live)
                let above = floorY.map { max(0, min(first.y, live.y) - $0) }
                return CurrentReading(caption: String(localized: "Distance"), value: info.length, isArea: false,
                                      segment: info, aboveFloor: above)
            }
        case .height:
            if let live = livePoint, let floorY {
                return CurrentReading(caption: String(localized: "Height from floor"), value: max(0, live.y - floorY),
                                      isArea: false)
            }
        case .area:
            if inProgress.count >= 2, let live = livePoint {
                let corners = snapsToStart ? inProgress : inProgress + [live]
                return CurrentReading(caption: String(localized: "Area"), value: Geometry.polygonArea(corners), isArea: true,
                                      perimeter: Geometry.perimeter(corners))
            }
        case .fit:
            return nil
        }
        guard let last = completed.last else { return nil }
        if let group = last.group, let summary = RepeatSummary(groupValues(group)), summary.count > 1 {
            let caption = String(localized: "Average of \(String(summary.count)) readings")
            return CurrentReading(caption: caption, value: summary.mean, isArea: false, samples: summary.count,
                                  plusMinus: summary.plusMinus)
        }
        return CurrentReading(caption: last.kind.localizedTitle, value: last.value, isArea: last.kind == .area,
                              segment: last.segment, aboveFloor: last.aboveFloor, perimeter: last.perimeter)
    }

    // MARK: ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let time = frame.timestamp
        guard time - lastFrameTime >= 1.0 / 30.0 else { return }
        lastFrameTime = time

        let size = arView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let orientation = arView.window?.windowScene?.interfaceOrientation ?? .portrait
        let toView = frame.displayTransform(for: orientation, viewportSize: size)
        let toImage = toView.inverted()
        let imageSize = CGSize(width: CVPixelBufferGetWidth(frame.capturedImage), height: CVPixelBufferGetHeight(frame.capturedImage))

        // Where the crosshair is in the camera image, then snapped onto a nearby edge or corner.
        let centre = CGPoint(x: 0.5, y: 0.5).applying(toImage)
        var imagePoint = CGPoint(x: centre.x * imageSize.width, y: centre.y * imageSize.height)
        var snap: EdgeSnap?
        var reading: (point: Vec3, quality: ReadingQuality)?
        let tracking: Bool
        if case .normal = frame.camera.trackingState { tracking = true } else { tracking = false }
        if tracking {
            if snapEnabled, mode != .fit, let found = findSnap(in: frame.capturedImage, at: imagePoint) {
                snap = found
                imagePoint.x += CGFloat(found.dx)
                imagePoint.y += CGFloat(found.dy)
            }
            let normalized = CGPoint(x: imagePoint.x / imageSize.width, y: imagePoint.y / imageSize.height)
            let onScreen = normalized.applying(toView)
            let viewPoint = CGPoint(x: onScreen.x * size.width, y: onScreen.y * size.height)
            reading = depthReading(frame: frame, normalized: normalized) ?? raycastReading(at: viewPoint)
            if snap != nil {
                snapScreenPointPending = viewPoint
            } else {
                snapScreenPointPending = nil
            }
        } else {
            snapScreenPointPending = nil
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
        updateFitFollow()

        if loupeEnabled, mode != .fit, tracking, time - lastLoupeTime >= 1.0 / 12.0 {
            lastLoupeTime = time
            loupeImage = loupe(from: frame.capturedImage, at: imagePoint)
        }

        guard time - lastPublishTime >= 1.0 / 15.0 else { return }
        lastPublishTime = time
        livePoint = point
        let message = trackingText(frame.camera.trackingState)
        if message != trackingMessage { trackingMessage = message }
        if newQuality != quality { quality = newQuality }
        if snapping != snapsToStart { snapsToStart = snapping }
        let kind = snap?.kind ?? .none
        if kind != snapKind { snapKind = kind }
        snapScreenPoint = snapScreenPointPending
        surfaceDistance = distance
        refreshLabels()
    }

    private var snapScreenPointPending: CGPoint?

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
        trackingMessage = String(localized: "Paused. Come back to this screen to keep measuring.")
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        trackingMessage = nil
    }

    // MARK: Readings

    /// Cuts a small square of the camera image around the crosshair and looks for an edge or corner in it.
    private func findSnap(in buffer: CVPixelBuffer, at point: CGPoint) -> EdgeSnap? {
        let side = 99
        let half = side / 2
        let cx = Int(point.x.rounded())
        let cy = Int(point.y.rounded())
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard CVPixelBufferGetPlaneCount(buffer) >= 1, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        guard cx - half >= 0, cy - half >= 0, cx + half < width, cy + half < height else { return nil }
        var pixels = [UInt8](repeating: 0, count: side * side)
        for row in 0..<side {
            let source = base.advanced(by: (cy - half + row) * rowBytes + (cx - half)).assumingMemoryBound(to: UInt8.self)
            for column in 0..<side {
                pixels[row * side + column] = source[column]
            }
        }
        guard let patch = LumaPatch(width: side, height: side, pixels: pixels) else { return nil }
        return EdgeSnapper.find(in: patch, radius: 48)
    }

    /// A zoomed-in, upright square of the camera image centred on the crosshair.
    private func loupe(from buffer: CVPixelBuffer, at point: CGPoint) -> UIImage? {
        let height = CGFloat(CVPixelBufferGetHeight(buffer))
        let side: CGFloat = 90
        // Core Image counts rows from the bottom of the image.
        let rect = CGRect(x: point.x - side / 2, y: height - point.y - side / 2, width: side, height: side)
        let image = CIImage(cvPixelBuffer: buffer).cropped(to: rect).oriented(.right)
        guard let cgImage = imageContext.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    /// The camera picture (upright) with its LiDAR depth and lens, for a 3D photo to measure later.
    /// Nil on iPhones without LiDAR, or before the first depth frame arrives.
    func captureDepthPhoto() -> DepthCapture? {
        guard let frame = arView.session.currentFrame,
              let depth = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let depthBuffer = depth.depthMap
        CVPixelBufferLockBaseAddress(depthBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthBuffer, .readOnly) }
        guard let depthBase = CVPixelBufferGetBaseAddress(depthBuffer) else { return nil }
        let width = CVPixelBufferGetWidth(depthBuffer)
        let height = CVPixelBufferGetHeight(depthBuffer)
        let depthRowBytes = CVPixelBufferGetBytesPerRow(depthBuffer)
        var depths = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = depthBase.advanced(by: y * depthRowBytes).assumingMemoryBound(to: Float32.self)
            for x in 0..<width { depths[y * width + x] = row[x] }
        }

        var confidence: [UInt8] = []
        if let confidenceBuffer = depth.confidenceMap,
           CVPixelBufferGetWidth(confidenceBuffer) == width, CVPixelBufferGetHeight(confidenceBuffer) == height {
            CVPixelBufferLockBaseAddress(confidenceBuffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(confidenceBuffer, .readOnly) }
            if let confidenceBase = CVPixelBufferGetBaseAddress(confidenceBuffer) {
                let confidenceRowBytes = CVPixelBufferGetBytesPerRow(confidenceBuffer)
                confidence = [UInt8](repeating: 0, count: width * height)
                for y in 0..<height {
                    let row = confidenceBase.advanced(by: y * confidenceRowBytes).assumingMemoryBound(to: UInt8.self)
                    for x in 0..<width { confidence[y * width + x] = row[x] }
                }
            }
        }
        guard let map = DepthMap(width: width, height: height, depth: depths, confidence: confidence) else { return nil }

        // The camera image is landscape; a quarter turn clockwise makes it upright for a phone held upright.
        let picture = CIImage(cvPixelBuffer: frame.capturedImage).oriented(.right)
        guard let cgImage = imageContext.createCGImage(picture, from: picture.extent) else { return nil }
        let intrinsics = frame.camera.intrinsics
        let resolution = frame.camera.imageResolution
        let camera = DepthCamera(fx: Double(intrinsics[0][0]), fy: Double(intrinsics[1][1]),
                                 cx: Double(intrinsics[2][0]), cy: Double(intrinsics[2][1]),
                                 imageWidth: Int(resolution.width), imageHeight: Int(resolution.height))
        return DepthCapture(image: UIImage(cgImage: cgImage), map: map, camera: camera)
    }

    /// Reads the LiDAR depth around a point in the camera image and turns it into a point in the room.
    private func depthReading(frame: ARFrame, normalized: CGPoint) -> (point: Vec3, quality: ReadingQuality)? {
        guard let depth = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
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
            return String(localized: "Camera tracking isn't available right now.")
        case .limited(let reason):
            switch reason {
            case .initializing: return String(localized: "Move your iPhone slowly to get started.")
            case .excessiveMotion: return String(localized: "Slow down a little.")
            case .insufficientFeatures: return String(localized: "Point at something with more detail or more light.")
            case .relocalizing: return String(localized: "Getting back on track…")
            @unknown default: return String(localized: "Move your iPhone slowly.")
            }
        }
    }

    // MARK: Repeated readings

    private func groupValues(_ group: Int) -> [Double] {
        completed.filter { $0.group == group }.map { $0.value }
    }

    // MARK: Drawing

    private func finish(kind: MeasurementKind, points: [Vec3]) {
        guard points.count >= 2 else { return }
        var group: Int?
        if repeatEnabled, kind != .area {
            if let open = openGroup, completed.last?.group == open, completed.last?.kind == kind,
               groupValues(open).count < Self.repeatTarget {
                group = open
            } else {
                group = nextGroup
                nextGroup += 1
            }
        }
        let measurement = CompletedMeasurement(id: nextID, kind: kind, points: points, floorY: floorY, group: group)
        nextID += 1
        let parent = Entity()
        for point in points {
            addMarker(point, in: parent)
        }
        for index in 1..<points.count {
            addLine(from: points[index - 1], to: points[index], in: parent)
        }
        if kind == .area, points.count >= 3, let first = points.first, let last = points.last {
            addLine(from: last, to: first, in: parent)
        }
        worldAnchor.addChild(parent)
        completedEntities[measurement.id] = parent
        completed.append(measurement)
        if let group {
            openGroup = groupValues(group).count < Self.repeatTarget ? group : nil
        }
        clearProgress()
        refreshLabels()
        announceResult(of: measurement)
    }

    private func announceResult(of measurement: CompletedMeasurement) {
        if let group = measurement.group, let summary = RepeatSummary(groupValues(group)) {
            if summary.count >= Self.repeatTarget {
                announce(String(localized: "Average \(speakLength(summary.mean)), plus or minus \(speakLength(summary.plusMinus))."))
            } else {
                announce(String(localized: "\(speakLength(measurement.value)). Measure the same thing again."))
            }
            return
        }
        switch measurement.kind {
        case .area:
            announce(String(localized: "Area \(speakArea(measurement.value))."))
        case .distance:
            announce(String(localized: "Distance \(speakLength(measurement.value))."))
        case .height:
            announce(String(localized: "Height \(speakLength(measurement.value))."))
        }
    }

    private func announce(_ text: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: text)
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
        case .fit:
            previewLine.isEnabled = false
        }
    }

    // MARK: The fit box

    /// While the box isn't placed, it follows the crosshair along the floor.
    private func updateFitFollow() {
        guard mode == .fit, !fitPlaced, let point = latestPoint, let floorY else { return }
        fitPosition = Vec3(point.x, floorY, point.z)
        updateFitTransform()
        fitRoot.isEnabled = true
    }

    private func updateFitTransform() {
        guard let fitPosition else { return }
        fitRoot.position = float3(fitPosition)
        fitRoot.orientation = simd_quatf(angle: Float(fitYaw * .pi / 180), axis: SIMD3<Float>(0, 1, 0))
    }

    private func rebuildFitBox() {
        for child in Array(fitRoot.children) {
            child.removeFromParent()
        }
        let w = fitSize.x
        let h = fitSize.y
        let d = fitSize.z
        var fill = UnlitMaterial(color: Theme.fitFill)
        fill.blending = .transparent(opacity: 0.28)
        let body = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(Float(w), Float(h), Float(d))), materials: [fill])
        body.position = SIMD3<Float>(0, Float(h / 2), 0)
        fitRoot.addChild(body)

        let xs = [-w / 2, w / 2]
        let zs = [-d / 2, d / 2]
        for y in [0.0, h] {
            addLine(from: Vec3(xs[0], y, zs[0]), to: Vec3(xs[1], y, zs[0]), in: fitRoot, color: Theme.fitEdge, thickness: 0.006)
            addLine(from: Vec3(xs[0], y, zs[1]), to: Vec3(xs[1], y, zs[1]), in: fitRoot, color: Theme.fitEdge, thickness: 0.006)
            addLine(from: Vec3(xs[0], y, zs[0]), to: Vec3(xs[0], y, zs[1]), in: fitRoot, color: Theme.fitEdge, thickness: 0.006)
            addLine(from: Vec3(xs[1], y, zs[0]), to: Vec3(xs[1], y, zs[1]), in: fitRoot, color: Theme.fitEdge, thickness: 0.006)
        }
        for x in xs {
            for z in zs {
                addLine(from: Vec3(x, 0, z), to: Vec3(x, h, z), in: fitRoot, color: Theme.fitEdge, thickness: 0.006)
            }
        }
        updateFitTransform()
    }

    /// Room position of a point given in the box's own coordinates.
    private func fitWorldPoint(_ local: Vec3) -> Vec3? {
        guard let fitPosition else { return nil }
        let angle = fitYaw * .pi / 180
        let x = local.x * cos(angle) + local.z * sin(angle)
        let z = -local.x * sin(angle) + local.z * cos(angle)
        return Vec3(fitPosition.x + x, fitPosition.y + local.y, fitPosition.z + z)
    }

    private func refreshLabels() {
        var result: [ScreenLabel] = []
        if mode == .fit {
            let w = fitSize.x
            let h = fitSize.y
            let d = fitSize.z
            let anchors: [(Int, Vec3, Double)] = [
                (-1, Vec3(0, 0, d / 2), w),
                (-2, Vec3(w / 2, 0, 0), d),
                (-3, Vec3(w / 2, h / 2, d / 2), h)
            ]
            for (id, local, value) in anchors {
                if let world = fitWorldPoint(local), let position = screenPosition(of: world) {
                    result.append(ScreenLabel(id: id, text: formatLength(value), position: position))
                }
            }
            labels = result
            return
        }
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

    private func addLine(from a: Vec3, to b: Vec3, in parent: Entity, color: UIColor = Theme.line, thickness: Float = 0.0025) {
        let line = ModelEntity(mesh: unitBox, materials: [UnlitMaterial(color: color)])
        place(line, from: float3(a), to: float3(b), thickness: thickness)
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

/// A camera picture with its depth, ready to save as a 3D photo.
struct DepthCapture {
    let image: UIImage
    let map: DepthMap
    let camera: DepthCamera
}

/// Draws the measurement labels onto a camera snapshot.
enum PhotoAnnotator {
    static func annotate(_ image: UIImage, labels: [ScreenLabel], viewSize: CGSize) -> UIImage {
        guard viewSize.width > 0, viewSize.height > 0, !labels.isEmpty else { return image }
        let factor = image.size.width / viewSize.width
        let factorY = image.size.height / viewSize.height
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 15 * factor, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            for label in labels {
                let text = label.text as NSString
                let size = text.size(withAttributes: attributes)
                let centre = CGPoint(x: label.position.x * factor, y: label.position.y * factorY)
                let box = CGRect(x: centre.x - size.width / 2 - 8 * factor, y: centre.y - size.height / 2 - 4 * factor,
                                 width: size.width + 16 * factor, height: size.height + 8 * factor)
                UIColor.black.withAlphaComponent(0.72).setFill()
                UIBezierPath(roundedRect: box, cornerRadius: box.height / 2).fill()
                text.draw(at: CGPoint(x: box.minX + 8 * factor, y: box.minY + 4 * factor), withAttributes: attributes)
            }
        }
    }
}

struct ARViewContainer: UIViewRepresentable {
    let engine: ARMeasureEngine

    func makeUIView(context: Context) -> ARView {
        engine.arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}
