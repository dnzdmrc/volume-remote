// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VolumeRemoteShared",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .library(name: "VolumeRemoteShared", targets: ["VolumeRemoteShared"]),
        .library(name: "VolumeRemoteTransport", targets: ["VolumeRemoteTransport"]),
    ],
    targets: [
        .target(name: "VolumeRemoteShared", path: "Sources/VolumeRemoteShared"),
        .target(
            name: "VolumeRemoteTransport",
            dependencies: ["VolumeRemoteShared"],
            path: "Sources/VolumeRemoteTransport"
        ),
        .testTarget(
            name: "VolumeRemoteSharedTests",
            dependencies: ["VolumeRemoteShared"],
            path: "Tests/VolumeRemoteSharedTests"
        ),
    ]
)
