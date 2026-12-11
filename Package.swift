// swift-tools-version: 5.9
// The measuring maths lives in a plain Swift package so it can be tested without a phone.
// The iPhone app compiles the same files directly (see Scripts/generate_project.py).
import PackageDescription

let package = Package(
    name: "WianTribeMeasure",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MeasureCore", targets: ["MeasureCore"])],
    targets: [
        .target(name: "MeasureCore", path: "Sources/Core"),
        .testTarget(name: "MeasureCoreTests", dependencies: ["MeasureCore"], path: "Tests/MeasureCoreTests")
    ]
)
