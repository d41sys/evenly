// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Evenly",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "EvenlyCore"),
        .executableTarget(
            name: "Evenly", dependencies: ["EvenlyCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "EvenlyCoreTests", dependencies: ["EvenlyCore"], resources: [.copy("Pictures")]),
    ]
)
