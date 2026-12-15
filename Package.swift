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
        .library(name: "Socket Completion", targets: ["Socket Completion"]),
        .library(name: "Socket Event", targets: ["Socket Event"]),
        .library(name: "Socket IP Address", targets: ["Socket IP Address"]),
    ],
    traits: [
        .trait(name: "Blocking", description: "Socket Blocking: IO.blocking(), socket operations that wait on a thread of Thread.Executor, ended by cancellation or a deadline"),
        .trait(name: "Event", description: "Socket Event: IO.events(), socket operations that wait for readiness on Kernel.Event.Actor (kqueue, epoll)"),
        .trait(
            name: "Completion",
            description: "Socket Completion: IO.completion() over Kernel.Completion.Actor (io_uring), and IO.platform()",
            enabledTraits: ["Event"]
        ),
        .trait(name: "IPAddress", description: "Socket IP Address: TCP connections and socket addresses from IP addresses"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/io", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/thread",
            branch: "main",
            traits: ["Event", .trait(name: "Completion", condition: .when(traits: ["Completion"]))]
        ),
        .package(url: "https://github.com/rule-codes/span", branch: "main", traits: ["Byte"]),
        .package(url: "https://github.com/rule-codes/ownership", branch: "main"),

        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
        .package(url: "https://github.com/rule-codes/linux-kernel", branch: "main"),
    ],
    targets: [
        .target(
            name: "Socket",
            dependencies: [
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Ownership", package: "ownership"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Completion", package: "thread"),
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
                .target(name: "Socket Completion"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Completion", package: "thread"),
                .product(name: "Kernel File", package: "kernel"),
                .product(name: "Linux Kernel", package: "linux-kernel", condition: .when(platforms: [.linux])),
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
            name: "Socket Completion",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Event"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Completion", package: "thread"),
            ]
        ),
        .testTarget(
            name: "Socket Completion Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Completion"),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Span", package: "span"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Completion", package: "thread"),
                .product(name: "Linux Kernel", package: "linux-kernel", condition: .when(platforms: [.linux])),
                .product(
                    name: "Linux Kernel Memory Standard",
                    package: "linux-kernel",
                    condition: .when(platforms: [.linux])
                ),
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
