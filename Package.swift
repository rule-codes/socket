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
        .library(name: "Socket Blocking", targets: ["Socket Blocking"]),
        .library(name: "Socket Event", targets: ["Socket Event"]),
        .library(name: "Socket IP Address", targets: ["Socket IP Address"]),
    ],
    traits: [
        .trait(name: "Blocking", description: "Socket Blocking: IO.blocking(), socket operations that wait in poll on a thread of Thread.Executor"),
        .trait(name: "Event", description: "Socket Event: IO.events(), socket operations that wait for readiness on Kernel.Event.Actor (kqueue, epoll)"),
        .trait(name: "IPAddress", description: "Socket IP Address: TCP connections and socket addresses from IP addresses"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/io", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main", traits: ["Event"]),
        .package(url: "https://github.com/rule-codes/span", branch: "main", traits: ["Byte"]),

        .package(url: "https://github.com/rule-codes/posix", branch: "main"),
        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
    ],
    targets: [
        .target(
            name: "Socket",
            dependencies: [
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
            ]
        ),
        .target(
            name: "Socket Blocking",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread", package: "thread"),
                .product(name: "POSIX Kernel Poll", package: "posix"),
            ]
        ),
        .target(
            name: "Socket Event",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread Event", package: "thread"),
            ]
        ),
        .testTarget(
            name: "Socket Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Blocking"),
                .target(name: "Socket Event"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Thread Event", package: "thread"),
            ],
            path: "Tests/Socket Tests"
        ),
        .testTarget(
            name: "Socket Blocking Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Blocking"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread", package: "thread"),
            ]
        ),
        .testTarget(
            name: "Socket Event Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Event"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread Event", package: "thread"),
            ]
        ),
        .target(
            name: "Socket IP Address",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "IP Address", package: "ip-address"),
            ]
        ),
        .testTarget(
            name: "Socket IP Address Tests",
            dependencies: [
                .target(name: "Socket IP Address"),
                .target(name: "Socket Blocking"),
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
