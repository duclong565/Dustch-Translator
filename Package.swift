// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Vorleser",
    platforms: [.macOS("26.0")],
    dependencies: [
        // Auto-update (appcast + EdDSA-signed zips on GitHub Releases).
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .executableTarget(
            name: "Vorleser",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Vorleser",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Translation"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
