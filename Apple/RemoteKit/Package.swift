// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-only
import PackageDescription

// What the remotes for iPhone, iPad and Apple TV are made of below their screens. The Mac is among
// the platforms for the tests, which run there with `swift test` and need no simulator.
let package = Package(
    name: "RemoteKit",
    platforms: [.iOS(.v15), .tvOS(.v15), .macOS(.v15)],
    products: [.library(name: "RemoteKit", targets: ["RemoteRules", "RemoteLink", "RemoteModel"])],
    targets: [
        // The protocol's messages, the state, and the rules for what is asked, when, and what is
        // said. No input or output. Everything here is tested from records.
        .target(name: "RemoteRules"),
        // What touches the device: the connection, the helpers found on the network, and what is
        // kept. Network.framework hands its answers to a queue, so it is in the Swift 5 mode.
        .target(name: "RemoteLink", dependencies: ["RemoteRules"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // What every screen shows and asks of: the one controller, the pictures and what is kept of them.
        .target(name: "RemoteModel", dependencies: ["RemoteRules", "RemoteLink"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // A clock and a connection that a test moves by hand, and the protocol's examples.
        .target(name: "RemoteTestSupport", dependencies: ["RemoteRules"], path: "Tests/RemoteTestSupport", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "RemoteRulesTests", dependencies: ["RemoteRules", "RemoteTestSupport"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "RemoteLinkTests", dependencies: ["RemoteLink", "RemoteTestSupport"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "RemoteModelTests", dependencies: ["RemoteModel", "RemoteTestSupport"], swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
