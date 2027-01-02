// swift-tools-version: 6.2
import PackageDescription

let kSwiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .defaultIsolation(MainActor.self)
]

let kPackage = Package(
    name: "LintStudioUI",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "LintStudioCore",
            targets: ["LintStudioCore"]
        ),
        .library(
            name: "LintStudioUI",
            targets: ["LintStudioUI"]
        )
    ],
    dependencies: [
        // Runs the features in Specs/ as tests. Only the spec target uses it, so a package that depends on this one
        // never fetches it.
        .package(url: "https://github.com/Joseph-Cursio/SwiftGherkin.git", from: "0.1.0")
    ],
    targets: [
        .target(
            name: "LintStudioCore",
            swiftSettings: kSwiftSettings
        ),
        .target(
            name: "LintStudioUI",
            dependencies: ["LintStudioCore"],
            swiftSettings: kSwiftSettings
        ),
        .testTarget(
            name: "LintStudioCoreTests",
            dependencies: ["LintStudioCore"],
            swiftSettings: kSwiftSettings
        ),
        .testTarget(
            name: "LintStudioUITests",
            dependencies: ["LintStudioUI", "LintStudioCore"],
            swiftSettings: kSwiftSettings
        ),
        // The living documentation: runs Specs/Features against the library. See Specs/README.md. It isn't on the main
        // actor by default, because SwiftGherkin runs the steps off it.
        .testTarget(
            name: "LintStudioCoreSpecs",
            dependencies: [
                "LintStudioCore",
                .product(name: "Gherkin", package: "SwiftGherkin"),
                .product(name: "GherkinTesting", package: "SwiftGherkin")
            ],
            path: "Specs/LintStudioCoreSpecs",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
