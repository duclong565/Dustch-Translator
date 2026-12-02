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
                .linkedFramework("WidgetKit"),
            ]
        ),
        // Desktop widget: an app extension, bundled into Vorleser.app/Contents/PlugIns by scripts/build.sh.
        .executableTarget(
            name: "VorleserWidget",
            path: "Sources/VorleserWidget",
            swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-application-extension"])],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]
        ),
    ]
)
