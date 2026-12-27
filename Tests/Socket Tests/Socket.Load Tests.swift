#if Completion && Event && Blocking && os(Linux)
    import Benchmark
    import Benchmark_Clock
    import Byte
    import Cardinal
    #if canImport(Glibc)
        import Glibc
    #endif
    import IO
    import Kernel
    import Kernel_Memory_Allocation
    import Memory
    import Socket
    import Socket_Blocking
    import Socket_Completion
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Synchronization
    import Testing
    import Thread_Completion
    import Thread_Event

    extension Socket {
        @Suite(.serialized, .timeLimit(.minutes(10)), .enabled(if: Kernel.IO.Uring.isSupported, "the kernel refuses io_uring"))
        struct Load {
            static let rounds = 20_000
            static let repetitions = 5
            static let connections = 64
            static let each = 500

            enum Read: Sendable {
                case copy
                case lease
            }

            struct Back: Sendable {
                let name: Swift.String
                let read: Read
                let make: @Sendable () async throws -> (io: IO<Socket.Capabilities>, hops: @Sendable () async -> Cardinal)
            }

            static let backs: [Back] = [
                Back(name: "events", read: .copy) {
                    let actor = try Kernel.Event.Actor()
                    return (.events(on: actor), { actor.hops })
                },
                Back(name: "blocking", read: .copy) {
                    (.blocking(), { .zero })
                },
                Back(name: "io_uring with buffers", read: .copy) {
                    let actor = try Kernel.Completion.Actor()
                    try await actor.provide(group: Kernel.Completion.Buffer.Group(1), count: 64, size: 16_384)
                    return (.completion(on: actor), { actor.hops })
                },
                Back(name: "io_uring with buffers, leased", read: .lease) {
                    let actor = try Kernel.Completion.Actor()
                    try await actor.provide(group: Kernel.Completion.Buffer.Group(1), count: 64, size: 16_384)
                    return (.completion(on: actor), { actor.hops })
                },
                Back(name: "io_uring in readiness mode", read: .copy) {
                    let actor = try Kernel.Completion.Actor()
                    return (.completion(on: actor), { actor.hops })
                },
            ]

            static func rounds(_ count: Int, read: Read, io: IO<Socket.Capabilities>) async throws -> Duration {
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                var client = try await Socket.connect(to: try #require(try listener.address), io: io)
                var accepted = try await listener.accept()
                let byte = [Byte(bitPattern: 1)]
                var received = 0
                let clock = ContinuousClock()
                let start = clock.now
                for _ in 0..<count {
                    try await client.writer.write(byte.span)
                    switch read {
                    case .copy:
                        received += try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 1).bytes.count

                    case .lease:
                        guard let lease = try await accepted.connection.reader.lease() else { break }
                        received += lease.count
                    }
                }
                let elapsed = clock.now - start
                #expect(received == count)
                await listener.close()
                return elapsed
            }

            static func echoes(_ count: Int, read: Read, io: IO<Socket.Capabilities>) async throws -> Duration {
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                var client = try await Socket.connect(to: try #require(try listener.address), io: io)
                let echo = Echo(try await listener.accept())
                let server = Task {
                    let byte = [Byte(bitPattern: 1)]
                    for _ in 0..<count {
                        switch read {
                        case .copy:
                            guard try await Stream.Laws.read(once: &echo.accepted.connection.reader, maximum: 1).bytes.count == 1 else { return }

                        case .lease:
                            guard try await echo.accepted.connection.reader.lease() != nil else { return }
                        }
                        try await echo.accepted.connection.writer.write(byte.span)
                    }
                }
                let byte = [Byte(bitPattern: 2)]
                var received = 0
                let clock = ContinuousClock()
                let start = clock.now
                for _ in 0..<count {
                    try await client.writer.write(byte.span)
                    received += try await Stream.Laws.read(once: &client.reader, maximum: 1).bytes.count
                }
                let elapsed = clock.now - start
                try await server.value
                #expect(received == count)
                await listener.close()
                return elapsed
            }

            final class Echo: @unchecked Sendable {
                var accepted: Socket.Accepted
                init(_ accepted: consuming Socket.Accepted) { self.accepted = accepted }
            }

            static func median(_ body: () async throws -> Duration) async throws -> Duration {
                var durations: [Duration] = []
                for _ in 0..<repetitions { durations.append(try await body()) }
                return durations.sorted()[durations.count / 2]
            }

            static func report(_ back: Back, _ form: Swift.String, _ duration: Duration, rounds: Int, hops: Cardinal) {
                let perRound = Double(UInt(hops)) / Double(rounds * repetitions)
                print("load \(back.name), \(form): median \(duration) of \(repetitions) runs of \(rounds) rounds; \(perRound) hops per round")
            }

            struct Level: Sendable, CustomTestStringConvertible {
                let connections: Int
                let size: Int

                var each: Int { max(1, (size > 1_024 ? 5_000 : 20_000) / Self.shrink / connections) }
                var total: Int { each * connections }
                var testDescription: Swift.String { "\(connections) connections, \(size) bytes" }

                #if DEBUG
                    static let shrink = 20
                #else
                    static let shrink = 1
                #endif

                static let all = [1, 100, 1_000].map { max(1, $0 / shrink) }.flatMap { connections in
                    [64, 65_536].map { Level(connections: connections, size: $0) }
                }
            }

            struct Choice: Sendable, CustomTestStringConvertible {
                let testDescription: Swift.String
                let make: @Sendable () async throws -> IO<Socket.Capabilities>

                static let all = [
                    Choice(testDescription: "events") { try .events() },
                    Choice(testDescription: "blocking") { .blocking() },
                    Choice(testDescription: "io_uring") { try await .completion() },
                    Choice(testDescription: "io_uring in readiness mode") { .completion(on: try Kernel.Completion.Actor()) },
                ]
            }

            struct Sample: Sendable {
                let processor: Duration
                let allocations: Cardinal
                let slowest: Duration
            }

            // SAFETY: one task at a time uses the connection and its buffer: the bursts run one after another.
            @safe final class End: @unchecked Sendable {
                var connection: Socket.Connection?
                let buffer: UnsafeMutableBufferPointer<Byte>

                init(_ connection: consuming Socket.Connection, size: Int) {
                    self.connection = consume connection
                    unsafe self.buffer = .allocate(capacity: size)
                    unsafe buffer.initialize(repeating: Byte(bitPattern: 1))
                }

                deinit { unsafe buffer.deallocate() }

                func receive() async throws(Socket.Failure) -> Bool {
                    var filled = 0
                    while unsafe filled < buffer.count {
                        var output = unsafe OutputSpan(buffer: UnsafeMutableBufferPointer(rebasing: buffer[filled...]), initializedCount: 0)
                        let ended = try await connection!.reader.read(into: &output) != nil
                        filled += output.count
                        if ended { return false }
                    }
                    return true
                }

                func send() async throws(Socket.Failure) {
                    try await connection!.writer.write(unsafe UnsafeBufferPointer(buffer).span)
                }
            }

            static func processor() -> Duration {
                var time = timespec()
                unsafe clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time)
                return .seconds(time.tv_sec) + .nanoseconds(time.tv_nsec)
            }

            static func sample(_ clients: [End], each: Int) async throws -> Sample {
                let time = processor()
                let count = try Memory.Allocation.Count.capture()
                let latencies = try await withThrowingTaskGroup(of: [Duration].self) { group in
                    for client in clients {
                        group.addTask {
                            var latencies: [Duration] = []
                            latencies.reserveCapacity(each)
                            let clock = ContinuousClock()
                            for _ in 0..<each {
                                let start = clock.now
                                try await client.send()
                                guard try await client.receive() else { break }
                                latencies.append(clock.now - start)
                            }
                            return latencies
                        }
                    }
                    var all: [Duration] = []
                    all.reserveCapacity(clients.count * each)
                    for try await part in group { all += part }
                    return all
                }
                let allocations = try Memory.Allocation.Count.capture().since(count).calls
                let used = processor() - time
                #expect(latencies.count == clients.count * each)
                let sorted = latencies.sorted()
                return Sample(processor: used, allocations: allocations, slowest: sorted[sorted.count * 99 / 100])
            }

            static func spread(_ values: [Double]) -> Swift.String {
                let sorted = values.sorted()
                func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }
                return "\(rounded(sorted[sorted.count / 2])) (\(rounded(sorted.first ?? 0)) to \(rounded(sorted.last ?? 0)))"
            }

            @Test(arguments: Level.all, Choice.all)
            func `echo under load`(at level: Level, on choice: Choice) async throws {
                let io = try await choice.make()
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let address = try #require(try listener.address)
                var clients: [End] = []
                var servers: [Task<Void, any Swift.Error>] = []
                for _ in 0..<level.connections {
                    let client = try await Socket.connect(to: address, io: io)
                    let accepted = try await listener.accept()
                    let server = End(accepted.connection, size: level.size)
                    clients.append(End(client, size: level.size))
                    servers.append(
                        Task {
                            while try await server.receive() { try await server.send() }
                        }
                    )
                }
                // SAFETY: a lock, since each burst appends from a detached task that the measuring thread only waits for.
                let samples = Mutex<[Sample]>([])
                let ends = clients
                let each = level.each
                let receipt = try await Measure.run("socket load", operations: level.total) {
                    Measure.block {
                        await #expect(throws: Never.self) {
                            let sample = try await Self.sample(ends, each: each)
                            samples.withLock { $0.append(sample) }
                        }
                    }
                }
                for client in ends { await client.connection.take()?.close() }
                for server in servers { try await server.value }
                await listener.close()
                await io.runner.shutdown()
                let measured = samples.withLock { Array($0.dropFirst()) }
                let total = Double(level.total)
                let rates = receipt.measurement.values.map { total / ($0.adjusted / .seconds(1)) / 1_000 }
                print(
                    "load | \(level.connections) | \(level.size) | \(choice.testDescription)"
                        + " | \(Self.spread(rates)) | \(Self.spread(measured.map { $0.slowest / .microseconds(1) }))"
                        + " | \(Self.spread(measured.map { $0.processor / .microseconds(1) / total }))"
                        + " | \(Self.spread(measured.map { Double(UInt($0.allocations)) / total })) |"
                )
            }

            @Test(arguments: backs.indices)
            func `one connection, each operation from a task of its own`(_ index: Int) async throws {
                let back = Self.backs[index]
                let (io, counted) = try await back.make()
                let before = await counted()
                let duration = try await Self.median { try await Self.rounds(Self.rounds, read: back.read, io: io) }
                Self.report(back, "one hop per operation", duration, rounds: Self.rounds, hops: (await counted()).subtract.saturating(before))
                await io.runner.shutdown()
            }

            @Test(arguments: backs.indices)
            func `one connection, lent to the back end through io.run`(_ index: Int) async throws {
                let back = Self.backs[index]
                let (io, counted) = try await back.make()
                let before = await counted()
                let duration = try await Self.median {
                    try await io.run { _ in try await Self.rounds(Self.rounds, read: back.read, io: io) }
                }
                Self.report(back, "lent", duration, rounds: Self.rounds, hops: (await counted()).subtract.saturating(before))
                await io.runner.shutdown()
            }

            @Test(arguments: backs.indices)
            func `one connection, each read waits for its byte`(_ index: Int) async throws {
                let back = Self.backs[index]
                let (io, counted) = try await back.make()
                let before = await counted()
                let duration = try await Self.median { try await Self.echoes(Self.rounds, read: back.read, io: io) }
                Self.report(back, "echo, each read waits", duration, rounds: Self.rounds, hops: (await counted()).subtract.saturating(before))
                await io.runner.shutdown()
            }

            @Test(arguments: backs.indices)
            func `many connections at once`(_ index: Int) async throws {
                let back = Self.backs[index]
                let (io, counted) = try await back.make()
                let before = await counted()
                let duration = try await Self.median {
                    let clock = ContinuousClock()
                    let start = clock.now
                    try await withThrowingTaskGroup(of: Duration.self) { group in
                        for _ in 0..<Self.connections {
                            group.addTask { try await Self.rounds(Self.each, read: back.read, io: io) }
                        }
                        try await group.waitForAll()
                    }
                    return clock.now - start
                }
                let rounds = Self.connections * Self.each
                Self.report(back, "\(Self.connections) connections at once", duration, rounds: rounds, hops: (await counted()).subtract.saturating(before))
                await io.runner.shutdown()
            }
        }
    }
#endif
