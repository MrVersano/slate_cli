// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Slate",
    // Use Swift 5 language mode while requiring Swift Testing in the toolchain.
    platforms: [.macOS("15.0")],
    products: [.executable(name: "slate", targets: ["Slate"])],
    targets: [
        .systemLibrary(name: "Curses"),
        .executableTarget(name: "Slate", dependencies: ["Curses"]),
        .testTarget(name: "SlateTests", dependencies: ["Slate"])
    ],
    swiftLanguageModes: [.v5]
)
