// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "SeirenMute",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "SeirenMuteCore"),
        // Single-threaded run-loop tool; Swift 6 isolation checking adds nothing here.
        .executableTarget(
            name: "seiren-mute",
            dependencies: ["SeirenMuteCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SeirenMuteCoreTests", dependencies: ["SeirenMuteCore"]),
    ]
)
