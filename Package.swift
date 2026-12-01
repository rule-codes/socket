// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "sockets",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Sockets", targets: ["Sockets"])
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/io-kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/threads", branch: "main"),
        .package(url: "https://github.com/rule-codes/executors", branch: "main"),
        .package(url: "https://github.com/rule-codes/span", branch: "main", traits: ["Byte"]),

        .package(url: "https://github.com/rule-codes/posix", branch: "main"),
    ],
    targets: [
        .target(
            name: "Sockets",
            dependencies: [
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Thread Actor", package: "threads"),
                .product(name: "Executors", package: "executors"),
                .product(name: "Span", package: "span"),
            ]
        ),
        .testTarget(
            name: "Sockets Tests",
            dependencies: [
                .target(name: "Sockets"),
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),

                .product(name: "Thread Actor", package: "threads"),
                .product(name: "Executors", package: "executors"),
                .product(name: "POSIX Kernel Poll", package: "posix"),
            ],
            path: "Tests/Sockets Tests"
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    let ecosystem: [SwiftSetting] = [
        .strictMemorySafety(),
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableExperimentalFeature("Lifetimes"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
    target.swiftSettings = (target.swiftSettings ?? []) + ecosystem
}
