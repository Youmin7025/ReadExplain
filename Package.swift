// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ReadExplain",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ReadExplain", targets: ["ReadExplain"])
    ],
    targets: [
        .executableTarget(
            name: "ReadExplain",
            path: "Sources/ReadExplain"
        )
    ]
)
