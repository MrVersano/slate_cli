// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Slate",
    // Use Swift 5 language mode while requiring Swift Testing in the toolchain.
    platforms: [.macOS("15.0")],
    products: [.executable(name: "slate", targets: ["Slate"])],
    dependencies: [
        .package(url: "https://github.com/tree-sitter/tree-sitter", exact: "0.25.10"),
        // The 0.7.4-with-generated-files tag includes the C parser required by SwiftPM.
        .package(url: "https://github.com/alex-pinkus/tree-sitter-swift", revision: "82bb3a533e0801fd2bbaa11dc49676e10bf41948"),
        // These releases declare their external scanners explicitly in SwiftPM.
        .package(url: "https://github.com/tree-sitter/tree-sitter-python", exact: "0.23.6"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-javascript", exact: "0.23.1"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-typescript", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-json", exact: "0.24.8"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-bash", exact: "0.25.1"),
        // The generated SQL parser is published on the gh-pages branch.
        .package(url: "https://github.com/DerekStride/tree-sitter-sql", revision: "2d088525f3f986108d969dab526a0d7129281e24"),
    ],
    targets: [
        .systemLibrary(name: "Curses"),
        .executableTarget(name: "Slate", dependencies: [
            "Curses",
            .product(name: "TreeSitter", package: "tree-sitter"),
            .product(name: "TreeSitterSwift", package: "tree-sitter-swift"),
            .product(name: "TreeSitterPython", package: "tree-sitter-python"),
            .product(name: "TreeSitterJavaScript", package: "tree-sitter-javascript"),
            .product(name: "TreeSitterTypeScript", package: "tree-sitter-typescript"),
            .product(name: "TreeSitterJSON", package: "tree-sitter-json"),
            .product(name: "TreeSitterBash", package: "tree-sitter-bash"),
            .product(name: "TreeSitterSql", package: "tree-sitter-sql"),
        ]),
        .testTarget(name: "SlateTests", dependencies: ["Slate"])
    ],
    swiftLanguageModes: [.v5]
)
