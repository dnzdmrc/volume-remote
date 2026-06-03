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
        .library(name: "VolumeRemoteViewModel", targets: ["VolumeRemoteViewModel"]),
    ],
    targets: [
        .target(name: "VolumeRemoteShared", path: "Sources/VolumeRemoteShared"),
        .target(
            name: "VolumeRemoteTransport",
            dependencies: ["VolumeRemoteShared"],
            path: "Sources/VolumeRemoteTransport"
        ),
        .target(
            name: "VolumeRemoteViewModel",
            dependencies: ["VolumeRemoteShared", "VolumeRemoteTransport"],
            path: "Sources/VolumeRemoteViewModel"
        ),
        .testTarget(
            name: "VolumeRemoteSharedTests",
            dependencies: ["VolumeRemoteShared"],
            path: "Tests/VolumeRemoteSharedTests"
        ),
        .testTarget(
            name: "VolumeRemoteViewModelTests",
            dependencies: ["VolumeRemoteViewModel"],
            path: "Tests/VolumeRemoteViewModelTests"
        ),
    ]
)
