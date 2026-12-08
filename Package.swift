// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "socket",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Socket", targets: ["Socket"]),
        .library(name: "Socket IP Address", targets: ["Socket IP Address"]),
    ],
    traits: [
        .trait(name: "IPAddress", description: "Socket IP Address: TCP connections and socket addresses from IP addresses")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/io-kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main"),
        .package(url: "https://github.com/rule-codes/span", branch: "main", traits: ["Byte"]),

        .package(url: "https://github.com/rule-codes/posix", branch: "main"),
        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
    ],
    targets: [
        .target(
            name: "Socket",
            dependencies: [
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Span", package: "span"),
                .product(name: "POSIX Kernel Poll", package: "posix"),
            ]
        ),
        .testTarget(
            name: "Socket Tests",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),

                .product(name: "Thread", package: "thread"),
                .product(name: "POSIX Kernel Poll", package: "posix"),
            ],
            path: "Tests/Socket Tests"
        ),
        .target(
            name: "Socket IP Address",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "IP Address", package: "ip-address"),
            ]
        ),
        .testTarget(
            name: "Socket IP Address Tests",
            dependencies: [
                .target(name: "Socket IP Address"),
                .product(name: "IO Kernel", package: "io-kernel"),
                .product(name: "Kernel", package: "kernel"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
