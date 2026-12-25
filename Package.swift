// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Evenly",
    platforms: [.macOS(.v26)],
    targets: [
        // Without the optimizer a picture of a whole window takes minutes to check, also in a test.
        .target(name: "EvenlyCore", swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(
            name: "Evenly", dependencies: ["EvenlyCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "EvenlyTests", dependencies: ["Evenly", "EvenlyCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "EvenlyCoreTests", dependencies: ["EvenlyCore"], resources: [.copy("Pictures")]),
    ]
)
