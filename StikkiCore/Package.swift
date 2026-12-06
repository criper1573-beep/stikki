// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StikkiCore",
    products: [
        .library(name: "StikkiCore", targets: ["StikkiCore"]),
    ],
    targets: [
        .target(name: "StikkiCore"),
        .testTarget(
            name: "StikkiCoreTests",
            dependencies: ["StikkiCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
