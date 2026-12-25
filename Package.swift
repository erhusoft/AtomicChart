// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AtomicChart",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AtomicChart", targets: ["AtomicChart"]),
    ],
    dependencies: [
        .package(path: "../AtomicCore"),
        .package(path: "../AtomicUI"),
    ],
    targets: [
        .target(name: "AtomicChart", dependencies: [
            .product(name: "AtomicCore", package: "AtomicCore"),
            .product(name: "AtomicUI", package: "AtomicUI"),
        ], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "AtomicChartTests", dependencies: ["AtomicChart"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
