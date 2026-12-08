// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EstadioCore",
    platforms: [
        .iOS(.v17),
        .tvOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "EstadioCore",
            targets: ["EstadioCore"]
        )
    ],
    targets: [
        .target(
            name: "EstadioCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "EstadioCoreTests",
            dependencies: ["EstadioCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
