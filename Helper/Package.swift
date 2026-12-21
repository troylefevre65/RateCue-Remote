// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-only
import PackageDescription

let package = Package(
    name: "RateCueRemoteHelper",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "remotectl", targets: ["remotectl"])
    ],
    targets: [
        // Logic with no input or output. Everything here is tested from records.
        .target(name: "RemoteCore"),
        // What touches the Mac: Apple Events to Music, RateCue's status file, Apple's search service.
        .target(name: "RemotePlatform", dependencies: ["RemoteCore"]),
        .executableTarget(name: "remotectl", dependencies: ["RemoteCore", "RemotePlatform"]),
        .testTarget(
            name: "RemoteCoreTests",
            dependencies: ["RemoteCore"],
            resources: [.copy("Fixtures")]
        )
    ]
)
