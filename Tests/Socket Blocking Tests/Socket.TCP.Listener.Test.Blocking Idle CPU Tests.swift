#if Blocking
    #if os(macOS)

        import Testing
        import IO
        import Kernel
        import Socket_Blocking

        extension Socket.TCP.Listener.Test {
            @Suite
            struct `Blocking Idle CPU` {}
        }

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU` {

            @Test
            func `blocking listener sleeps in kernel during idle accept`() async throws {
                let measurement = Measurement()
                let baseServerIO = IO<Socket.Capabilities>.blocking()
                let listenerIO = measurement.wrap.listener(wrapping: baseServerIO)
                let clientIO = IO<Socket.Capabilities>.blocking()
                let listener = try await Socket.TCP.Listener.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: listenerIO
                )
                let port = try await listener.port()

                try await withThrowingDiscardingTaskGroup { group in
                    group.addTask {
                        let connection = try await listener.accept(io: baseServerIO)
                        await connection.close()
                    }
                    group.addTask {
                        try await Task.sleep(for: .milliseconds(100))
                        let descriptor = try await clientIO.open(Socket.TCP.Listener.Test.client(port: port))
                        await clientIO.close(consume descriptor)
                    }
                }

                let samples = measurement.snapshot()
                let before = try #require(samples.before)
                let after = try #require(samples.after)
                #expect(
                    before.thread == after.thread,
                    "CPU samples must bracket the accept on one listener executor thread"
                )

                let cpuDelta = after.instant.offset - before.instant.offset
                #expect(
                    cpuDelta < .milliseconds(10),
                    "blocking listener must not hot-spin while waiting for a connection; \(cpuDelta) CPU on the listener thread"
                )
            }
        }

    #endif
#endif
