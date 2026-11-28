// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "DisplayProfiles",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "DisplayProfiles", path: "Sources/DisplayProfiles"),
        .testTarget(name: "DisplayProfilesTests", dependencies: ["DisplayProfiles"], path: "Tests/DisplayProfilesTests"),
    ]
)
