// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Vorleser",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "Vorleser",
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
