// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AegisDocs",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AegisDocs", targets: ["AegisDocs"]),
        .executable(name: "aegisdocs-mcp", targets: ["AegisDocsMCP"])
    ],
    targets: [
        .executableTarget(
            name: "AegisDocs",
            path: "Sources/AegisDocs",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("WebKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("JavaScriptCore"),
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Security"),
                .linkedFramework("EventKit")
            ]
        ),
        .executableTarget(
            name: "AegisDocsMCP",
            path: "Sources/AegisDocsMCP"
        ),
        .testTarget(
            name: "AegisDocsTests",
            dependencies: ["AegisDocs"],
            path: "Tests/AegisDocsTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
