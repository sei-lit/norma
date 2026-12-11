// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "norma",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "norma", targets: ["norma"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "602.0.0"..<"604.0.0"),
    ],
    targets: [
        // Rule, violation, config, suppression and report models. Knows nothing about Swift syntax.
        .target(name: "NormaCore"),
        // Front end that reads SwiftUI source and reports findings for the project rules.
        .target(
            name: "NormaSwift",
            dependencies: [
                "NormaCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ]
        ),
        // Argument parsing, file discovery and output.
        .target(name: "NormaCLI", dependencies: ["NormaCore", "NormaSwift"]),
        .executableTarget(name: "norma", dependencies: ["NormaCLI"]),
        .testTarget(name: "NormaCoreTests", dependencies: ["NormaCore"]),
        .testTarget(name: "NormaSwiftTests", dependencies: ["NormaSwift", "NormaCore"]),
        .testTarget(
            name: "NormaCLITests",
            dependencies: ["NormaCLI", "NormaCore"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
