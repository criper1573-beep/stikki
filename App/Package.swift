// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Stikki",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Stikki", targets: ["Stikki"]),
    ],
    dependencies: [
        .package(path: "../StikkiCore"),
        .package(url: "https://github.com/rive-app/rive-ios", from: "6.24.0"),
    ],
    targets: [
        .executableTarget(
            name: "Stikki",
            dependencies: [
                .product(name: "StikkiCore", package: "StikkiCore"),
                .product(name: "RiveRuntime", package: "rive-ios"),
            ],
            path: "Sources/Stikki",
            resources: [.copy("Resources")]
        ),
    ]
)
