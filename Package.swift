// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BookContextTranslator",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "BookContextTranslator",
            targets: ["BookContextTranslator"]
        )
    ],
    targets: [
        .executableTarget(
            name: "BookContextTranslator",
            path: "Sources/BookContextTranslator",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AVFoundation")
            ]
        ),
        .testTarget(
            name: "BookContextTranslatorTests",
            dependencies: ["BookContextTranslator"],
            path: "Tests/BookContextTranslatorTests"
        )
    ]
)
