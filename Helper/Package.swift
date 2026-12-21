// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-only
import PackageDescription

// The targets that use Grand Central Dispatch queues, AppleScript and Network.framework are
// compiled in the Swift 5 language mode. RemoteCore, which has no input or output, is in Swift 6.
let queues: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "RateCueRemoteHelper",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "ratecue-remote-helper", targets: ["ratecue-remote-helper"]),
        .executable(name: "remotectl", targets: ["remotectl"])
    ],
    targets: [
        // Logic with no input or output. Everything here is tested from records.
        .target(name: "RemoteCore"),
        // What touches the Mac: Apple Events to Music, RateCue's status file, Apple's search service,
        // and the listener that only this Mac can reach.
        .target(name: "RemotePlatform", dependencies: ["RemoteCore"], swiftSettings: queues),
        .executableTarget(name: "ratecue-remote-helper", dependencies: ["RemoteCore", "RemotePlatform"], swiftSettings: queues),
        .executableTarget(name: "remotectl", dependencies: ["RemoteCore", "RemotePlatform"], swiftSettings: queues),
        // The stand-in for Music that both test targets use.
        .target(name: "RemoteTestSupport", dependencies: ["RemoteCore"], path: "Tests/RemoteTestSupport", swiftSettings: queues),
        .testTarget(
            name: "RemoteCoreTests",
            dependencies: ["RemoteCore", "RemoteTestSupport"],
            resources: [.copy("Fixtures")],
            swiftSettings: queues
        ),
        .testTarget(
            name: "RemotePlatformTests",
            dependencies: ["RemoteCore", "RemotePlatform", "RemoteTestSupport"],
            swiftSettings: queues
        )
    ]
)
