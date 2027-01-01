#if Event && Blocking && !os(Windows)
    import Clock_Concurrency
    import IO
    import Kernel
    import Socket
    import Socket_Event
    import Standard_Library_Extensions_Test_Support
    import Testing

    @Suite(.hang)
    struct `Socket.Step Tests` {

        struct Scripted: _Concurrency.Clock {
            typealias Instant = Clock.Test.Instant

            let now = Clock.Test().now
            let minimumResolution = Duration.zero
            let wait: @Sendable (Duration) async throws -> Void

            func sleep(until deadline: Instant, tolerance: Duration?) async throws {
                try await wait(now.duration(to: deadline))
            }
        }

        static let addresses = [1, 2, 3].map { Socket.Address.ipv4(.loopback(port: $0)) }
        static let refused = Socket.Failure.right(.platform(.ECONNREFUSED))

        static func port(_ address: Socket.Address) -> Swift.String {
            guard case .ipv4(let address) = address else { return "none" }
            return "\(address.port)"
        }

        static func forever() async {
            for await _ in AsyncStream<Never>.makeStream().stream {}
        }

        @Test
        func `the next address starts after the delay, and the winner ends the ones that are silent`() async throws {
            let log = Socket.Capabilities.Log()
            let io = try Socket.Capabilities.events(connect: { _, address in
                log("connect \(Self.port(address))")
                if Self.port(address) == "1" {
                    await Self.forever()
                    log("ended 1")
                }
            })
            let clock = Scripted { delay in log("wait \(delay)") }
            let connection = try await Socket.connect(
                toFirstOf: Array(Self.addresses.prefix(2)),
                delay: .seconds(7),
                io: io,
                clock: clock
            )
            #expect(log.entries.sorted() == ["connect 1", "connect 2", "ended 1", "wait 7.0 seconds"])
            #expect(log.entries.firstIndex(of: "wait 7.0 seconds") ?? 9 < log.entries.firstIndex(of: "connect 2") ?? 0)
            await connection.close()
        }

        @Test
        func `a refusal starts the next address at once, whatever is left of the delay`() async throws {
            let io = try Socket.Capabilities.events(connect: { _, address throws(Socket.Failure) in
                if Self.port(address) != "3" { throw Self.refused }
            })
            let connection = try await Socket.connect(
                toFirstOf: Self.addresses,
                io: io,
                clock: Scripted { _ in await Self.forever() }
            )
            await connection.close()
        }

        @Test
        func `a delay longer than a day is waited in full`() async throws {
            let log = Socket.Capabilities.Log()
            let io = try Socket.Capabilities.events(connect: { _, address in
                if Self.port(address) == "1" { await Self.forever() }
            })
            let connection = try await Socket.connect(
                toFirstOf: Array(Self.addresses.prefix(2)),
                delay: .seconds(200_000),
                io: io,
                clock: Scripted { delay in log("\(delay)") }
            )
            #expect(log.entries == ["86400.0 seconds", "86400.0 seconds", "27200.0 seconds"])
            await connection.close()
        }

        @Test
        func `the two families take turns, and the last address has no delay after it`() async throws {
            let log = Socket.Capabilities.Log()
            let io = try Socket.Capabilities.events(
                open: { _, _ throws(Socket.Failure) in throw Self.refused },
                connect: { _, _ in }
            )
            let six = Socket.Address.ipv6(.loopback(port: 6))
            let failure = await #expect(throws: Socket.Unreachable.self) {
                _ = try await Socket.connect(
                    toFirstOf: [Self.addresses[0], Self.addresses[1], six],
                    io: io,
                    clock: Scripted { _ in
                        log("wait")
                        await Self.forever()
                    }
                )
            }
            #expect(failure?.attempts.map { $0.address.family } == [.inet, .inet6, .inet])
            #expect(log.entries.count <= 2)
        }
    }
#endif
