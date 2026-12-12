import Foundation

/// The camera that took a 3D photo: its lens (intrinsics) in pixels of the camera image, which is landscape
/// (for example 1920 × 1440) even when the phone was held upright.
public struct DepthCamera: Codable, Equatable {
    public var fx: Double
    public var fy: Double
    public var cx: Double
    public var cy: Double
    public var imageWidth: Int
    public var imageHeight: Int

    public init(fx: Double, fy: Double, cx: Double, cy: Double, imageWidth: Int, imageHeight: Int) {
        self.fx = fx
        self.fy = fy
        self.cx = cx
        self.cy = cy
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
    }
}

/// The LiDAR depth saved with a 3D photo: metres from the camera for each pixel of a small grid (256 × 192),
/// and how confident the sensor was (0 low, 1 medium, 2 high). Same view as the camera image, landscape.
public struct DepthMap: Equatable {
    public let width: Int
    public let height: Int
    public let depth: [Float]
    public let confidence: [UInt8]

    public init?(width: Int, height: Int, depth: [Float], confidence: [UInt8]) {
        guard width > 0, height > 0, depth.count == width * height,
              confidence.isEmpty || confidence.count == width * height else { return nil }
        self.width = width
        self.height = height
        self.depth = depth
        self.confidence = confidence
    }

    /// Depth values (32-bit floats, little-endian) followed by one confidence byte per pixel.
    public func encoded() -> Data {
        var data = Data(capacity: depth.count * 5)
        for value in depth {
            var bits = value.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: confidence.isEmpty ? [UInt8](repeating: 2, count: depth.count) : confidence)
        return data
    }

    public init?(data: Data, width: Int, height: Int) {
        let count = width * height
        guard count > 0, data.count == count * 5 else { return nil }
        let bytes = [UInt8](data)
        var depth = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let offset = index * 4
            let bits = UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8
                | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
            depth[index] = Float(bitPattern: bits)
        }
        self.init(width: width, height: height, depth: depth, confidence: Array(bytes[(count * 4)...]))
    }
}

/// A line measured on a 3D photo. Ends are 0–1 across and down the upright photo.
public struct PhotoLine: Codable, Equatable, Identifiable {
    public var id: UUID
    public var start: Vec2
    public var end: Vec2
    public var length: Double
    /// Both ends had confident LiDAR readings within 3.5 m.
    public var confident: Bool

    public init(id: UUID = UUID(), start: Vec2, end: Vec2, length: Double, confident: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.length = length
        self.confident = confident
    }
}

/// A saved 3D photo: the camera picture, its depth map and the lines measured on it.
public struct DepthPhotoRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var date: Date
    public var title: String
    /// Upright JPEG in the app's 3D photos folder.
    public var imageFile: String
    /// `DepthMap.encoded()` in the same folder.
    public var depthFile: String
    public var depthWidth: Int
    public var depthHeight: Int
    public var camera: DepthCamera
    public var lines: [PhotoLine]
    public var projectID: UUID?

    public init(id: UUID = UUID(), date: Date = Date(), title: String, imageFile: String, depthFile: String,
                depthWidth: Int, depthHeight: Int, camera: DepthCamera, lines: [PhotoLine] = [],
                projectID: UUID? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.imageFile = imageFile
        self.depthFile = depthFile
        self.depthWidth = depthWidth
        self.depthHeight = depthHeight
        self.camera = camera
        self.lines = lines
        self.projectID = projectID
    }
}

/// Measuring between two points tapped on a 3D photo.
public enum DepthPhotoGeometry {
    public struct Distance: Equatable {
        public let metres: Double
        /// Both ends had confident readings within 3.5 m of the camera.
        public let confident: Bool
    }

    /// A point on the upright photo (0–1 across, 0–1 down) as a pixel of the landscape camera image.
    /// The upright photo is the camera image turned a quarter turn clockwise.
    public static func cameraPixel(fromUpright point: Vec2, camera: DepthCamera) -> Vec2 {
        Vec2(point.y * Double(camera.imageWidth), (1 - point.x) * Double(camera.imageHeight))
    }

    /// The median of the confident depth readings within `radius` cells of a camera pixel, and whether
    /// there were enough confident ones. Falls back to every reading when too few are confident.
    public static func depth(atCameraPixel pixel: Vec2, map: DepthMap, camera: DepthCamera,
                             radius: Int = 2) -> (metres: Double, confident: Bool)? {
        let x = Int(pixel.x / Double(camera.imageWidth) * Double(map.width))
        let y = Int(pixel.y / Double(camera.imageHeight) * Double(map.height))
        let cx = min(max(x, 0), map.width - 1)
        let cy = min(max(y, 0), map.height - 1)
        var sure: [Float] = []
        var any: [Float] = []
        for row in max(0, cy - radius)...min(map.height - 1, cy + radius) {
            for column in max(0, cx - radius)...min(map.width - 1, cx + radius) {
                let index = row * map.width + column
                let value = map.depth[index]
                guard value.isFinite, value > 0.05 else { continue }
                any.append(value)
                if map.confidence.isEmpty || map.confidence[index] >= 1 { sure.append(value) }
            }
        }
        let confident = sure.count >= 5
        let values = (confident ? sure : any).sorted()
        guard !values.isEmpty else { return nil }
        return (Double(values[values.count / 2]), confident)
    }

    /// The point in front of the camera (metres; x right, y down, z forward) seen at a camera pixel at a depth.
    public static func point(atCameraPixel pixel: Vec2, depth: Double, camera: DepthCamera) -> Vec3 {
        Vec3((pixel.x - camera.cx) * depth / camera.fx, (pixel.y - camera.cy) * depth / camera.fy, depth)
    }

    /// The real distance between two points tapped on the upright photo.
    public static func distance(from start: Vec2, to end: Vec2, map: DepthMap, camera: DepthCamera) -> Distance? {
        let a = cameraPixel(fromUpright: start, camera: camera)
        let b = cameraPixel(fromUpright: end, camera: camera)
        guard let depthA = depth(atCameraPixel: a, map: map, camera: camera),
              let depthB = depth(atCameraPixel: b, map: map, camera: camera) else { return nil }
        let pointA = point(atCameraPixel: a, depth: depthA.metres, camera: camera)
        let pointB = point(atCameraPixel: b, depth: depthB.metres, camera: camera)
        let confident = depthA.confident && depthB.confident && max(depthA.metres, depthB.metres) <= 3.5
        return Distance(metres: pointA.distance(to: pointB), confident: confident)
    }
}
