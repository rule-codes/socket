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
        .trait(name: "IPAddress", description: "Socket IP Address: a socket address from an IP address and a port, and back")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/ip-address",
            branch: "main",
            traits: [.trait(name: "ISO_9945", condition: .when(traits: ["IPAddress"]))]
        ),
        .package(url: "https://github.com/rule-codes/iterator", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/ownership", branch: "main"),
        .package(url: "https://github.com/rule-codes/pair", branch: "main"),
        .package(url: "https://github.com/rule-codes/stream", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main", traits: ["Event"]),
    ],
    targets: [
        .target(
            name: "Socket",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Iterator", package: "iterator"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Kernel Event", package: "kernel"),
                .product(name: "Ownership", package: "ownership"),
                .product(name: "Pair", package: "pair"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Event Stream", package: "thread"),
            ]
        ),
        .target(
            name: "Socket IP Address",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IP Address", package: "ip-address"),
                .product(name: "IP Address ISO 9945", package: "ip-address"),
                .product(name: "Kernel", package: "kernel"),
            ]
        ),
        .testTarget(
            name: "Socket Tests",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Clock Concurrency", package: "clock"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Kernel Event", package: "kernel"),
                .product(name: "Pair", package: "pair"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Stream Test Support", package: "stream"),
                .product(name: "Thread Event", package: "thread"),
            ]
        ),
        .testTarget(
            name: "Socket IP Address Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket IP Address"),
                .product(name: "IP Address", package: "ip-address"),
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
