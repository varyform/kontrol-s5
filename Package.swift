// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KontrolS5",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "KontrolS5", targets: ["KontrolS5"]),
    ],
    dependencies: [
        // Updates from the GitHub releases (bin/publish-release writes their appcast).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        // Everything that can be tested without the hardware: the S5 layout,
        // Djay catalog and mapping, bridge logic, LED and screen rendering,
        // and the NI service message format.
        .target(name: "S5Kit"),
        // The menu bar app: HID, CoreMIDI and the NI service transport.
        .executableTarget(name: "KontrolS5", dependencies: ["S5Kit", .product(name: "Sparkle", package: "Sparkle")]),
        .testTarget(name: "S5KitTests", dependencies: ["S5Kit"]),
    ]
)
