#if Completion && os(Linux)
    import Byte
    import Cardinal
    import IO
    import Kernel
    import Memory
    import Socket
    import Socket_Blocking
    import Socket_Completion
    import Socket_Event
    import Stream
    import Stream_Test_Support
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
