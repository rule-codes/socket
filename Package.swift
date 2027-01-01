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
        .trait(name: "Blocking", description: "Socket Blocking: IO.blocking(), sockets that wait on a thread per waiting call"),
        .trait(name: "Completion", description: "Socket Completion: IO.completion(), sockets over io_uring on Linux, with leases of the kernel's own buffers, and over a completion port on Windows"),
        .trait(name: "Event", description: "Socket Event: IO.events(), sockets that wait for readiness on Kernel.Event.Actor (kqueue, epoll)"),
        .trait(name: "IPAddress", description: "Socket IP Address: a socket address from an IP address and a port, and back"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/benchmark", branch: "main", traits: ["Clock"]),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/async", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
        .package(url: "https://github.com/rule-codes/either", branch: "main"),
        .package(url: "https://github.com/rule-codes/io", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/ip-address",
            branch: "main",
            traits: [.trait(name: "ISO_9945", condition: .when(traits: ["IPAddress"]))]
        ),
        .package(url: "https://github.com/rule-codes/iterator", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/ownership", branch: "main"),
        .package(url: "https://github.com/rule-codes/memory", branch: "main"),
        .package(url: "https://github.com/rule-codes/pair", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/stream", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main", traits: ["Event", "Lease", .trait(name: "Completion", condition: .when(traits: ["Completion"]))]),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "Socket",
            dependencies: [
                .product(name: "Async Lifecycle", package: "async", condition: .when(platforms: [.windows])),
                .product(name: "Byte", package: "byte"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Either", package: "either", condition: .when(platforms: [.windows])),
                .product(name: "IO", package: "io"),
                .product(name: "Iterator", package: "iterator"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Kernel Event", package: "kernel"),
                .product(name: "Ownership", package: "ownership"),
                .product(name: "Pair", package: "pair"),
                .product(name: "Product Macro", package: "product"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Lease", package: "thread"),
            ]
        ),
        .target(
            name: "Socket Completion",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "Async Lifecycle", package: "async", condition: .when(platforms: [.windows], traits: ["Completion"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Completion"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Completion"])),
                .product(name: "Either", package: "either", condition: .when(platforms: [.windows], traits: ["Completion"])),
                .product(name: "IO", package: "io", condition: .when(traits: ["Completion"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Completion"])),
                .product(name: "Kernel Completion", package: "kernel", condition: .when(traits: ["Completion"])),
                .product(name: "Kernel Event", package: "kernel", condition: .when(traits: ["Completion"])),
                .product(name: "Memory", package: "memory", condition: .when(traits: ["Completion"])),
                .product(name: "Thread Completion", package: "thread", condition: .when(traits: ["Completion"])),
                .product(name: "Thread Event", package: "thread", condition: .when(traits: ["Completion"])),
                .product(name: "Thread Lease", package: "thread", condition: .when(traits: ["Completion"])),
            ]
        ),
        .target(
            name: "Socket Event",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IO", package: "io", condition: .when(traits: ["Event"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Event"])),
                .product(name: "Kernel Event", package: "kernel", condition: .when(traits: ["Event"])),
                .product(name: "Thread Event", package: "thread", condition: .when(traits: ["Event"])),
            ]
        ),
        .target(
            name: "Socket Blocking",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "Async Lifecycle", package: "async", condition: .when(traits: ["Blocking"])),
                .product(name: "Byte", package: "byte", condition: .when(platforms: [.windows], traits: ["Blocking"])),
                .product(name: "Either", package: "either", condition: .when(traits: ["Blocking"])),
                .product(name: "IO", package: "io", condition: .when(traits: ["Blocking"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Blocking"])),
                .product(name: "Kernel Event", package: "kernel", condition: .when(traits: ["Blocking"])),
                .product(name: "Thread", package: "thread", condition: .when(traits: ["Blocking"])),
            ]
        ),
        .target(
            name: "Socket IP Address",
            dependencies: [
                .target(name: "Socket"),
                .product(name: "IP Address", package: "ip-address", condition: .when(traits: ["IPAddress"])),
                .product(name: "IP Address ISO 9945", package: "ip-address", condition: .when(traits: ["IPAddress"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["IPAddress"])),
            ]
        ),
        .testTarget(
            name: "Socket Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket Blocking"),
                .target(name: "Socket Completion"),
                .target(name: "Socket Event"),
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Blocking", "Event"])),
                .product(name: "Benchmark Clock", package: "benchmark", condition: .when(traits: ["Blocking", "Event"])),
                .product(name: "Byte", package: "byte"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Blocking", "Event"])),
                .product(name: "IO", package: "io"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Kernel Completion", package: "kernel"),
                .product(name: "Kernel Event", package: "kernel"),
                .product(name: "Kernel Memory Allocation", package: "kernel"),
                .product(name: "Memory", package: "memory", condition: .when(traits: ["Completion"])),
                .product(name: "Ownership", package: "ownership"),
                .product(name: "Pair", package: "pair"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Stream Test Support", package: "stream"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Thread Completion", package: "thread"),
                .product(name: "Thread Event", package: "thread"),
                .product(name: "Thread Lease", package: "thread"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "Socket IP Address Tests",
            dependencies: [
                .target(name: "Socket"),
                .target(name: "Socket IP Address"),
                .product(name: "IP Address", package: "ip-address", condition: .when(traits: ["IPAddress"])),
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
