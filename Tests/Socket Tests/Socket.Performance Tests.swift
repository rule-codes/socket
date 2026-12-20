#if Event && Blocking && !os(Windows)
    import Benchmark
    import Benchmark_Clock
    import Byte
    import IO
    import Kernel
    import Socket
    import Socket_Blocking
    #if Completion && os(Linux)
        import Socket_Completion
    #endif
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Testing
    import Thread
    import Thread_Event

    extension Socket {
        @Suite(.serialized, .timeLimit(.minutes(5)))
        struct Latency {

            final class Echo: @unchecked Sendable {
                var client: Socket.Connection?
                var listener: Socket.Listener?
                let server: Task<Void, Never>

                init(io: IO<Socket.Capabilities>) async throws {
                    let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                    let client = try await Socket.connect(to: try #require(try listener.address), io: io)
                    let accepted = try await listener.accept()
                    let box = Accepted(accepted)
                    self.listener = consume listener
                    self.client = consume client
                    self.server = Task {
                        let byte = [Byte(bitPattern: 1)]
                        do {
                            while try await Stream.Laws.read(once: &box.accepted.connection.reader, maximum: 1).bytes.count == 1 {
                                try await box.accepted.connection.writer.write(byte.span)
                            }
                        } catch {}
                    }
                }

                func rounds(_ count: Int) async {
                    let byte = [Byte(bitPattern: 2)]
                    await #expect(throws: Never.self) {
                        for _ in 0..<count {
                            try await self.client!.writer.write(byte.span)
                            let got = try await Stream.Laws.read(once: &self.client!.reader, maximum: 1)
                            #expect(got.bytes.count == 1)
                        }
                    }
                }

                func close() async {
                    await client.take()?.close()
                    await server.value
                    await listener.take()?.close()
                }
            }

            final class Accepted: @unchecked Sendable {
                var accepted: Socket.Accepted
                init(_ accepted: consuming Socket.Accepted) { self.accepted = accepted }
            }

            static func echo(_ name: Swift.String, io: IO<Socket.Capabilities>) async throws {
                let echo = try await Echo(io: io)
                let operations = 1_000
                let receipt = try await Measure.run("socket echo, \(name)", operations: operations) {
                    Measure.block {
                        await echo.rounds(operations)
                    }
                }
                await echo.close()
                await io.runner.shutdown()
                #expect(receipt.measurement.values.count == 10)
            }

            @Test
            func `benchmark: an echo round trip of one byte on events`() async throws {
                try await Self.echo("events", io: try .platform())
            }

            @Test
            func `benchmark: an echo round trip of one byte on blocking`() async throws {
                try await Self.echo("blocking", io: .blocking())
            }

            #if Completion && os(Linux)
                @Test(.enabled(if: Kernel.IO.Uring.isSupported, "the kernel refuses io_uring"))
                func `benchmark: an echo round trip of one byte on io_uring`() async throws {
                    try await Self.echo("io_uring", io: try await .completion())
                }
            #endif
        }
    }
#endif
