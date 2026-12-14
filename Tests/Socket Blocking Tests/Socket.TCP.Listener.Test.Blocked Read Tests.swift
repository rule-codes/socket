#if Blocking
    import IO
    import Kernel
    import Socket_Blocking
    import Span
    import Testing
    import Thread

    extension Socket.TCP.Listener.Test {
        @Suite
        struct `Blocked Read` {}
    }

    extension Socket.TCP.Listener.Test.`Blocked Read` {

        static func connected<Result>(
            io: IO<Socket.Capabilities>,
            _ body: (borrowing Socket.TCP.Connection, borrowing Socket.Handle) async throws -> Result
        ) async throws -> Result {
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let port = try await listener.port()
            let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            try POSIX.Kernel.Socket.Connect.connect(
                socket,
                address: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port)
            )
            let client = try await io.open(consume socket)
            let server = try await listener.accept()
            let result = try await body(server, client)
            await io.close(consume client)
            await server.close()
            return result
        }

        static func read(_ server: borrowing Socket.TCP.Connection) async -> Socket.Error? {
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 16, alignment: 1)
            defer { unsafe buffer.deallocate() }
            do throws(Socket.Error) {
                _ = unsafe try await server.read(into: buffer)
                return nil
            } catch {
                return error
            }
        }

        @Test
        func `cancelling the task ends a blocked read at once with cancelled`() async throws {
            let executor = Thread.Executor(mode: .serial)
            defer { executor.shutdown() }
            let io = IO<Socket.Capabilities>.blocking(on: executor)
            let (ready, readiness) = AsyncStream<Void>.makeStream()

            let reading = Task { () async throws -> Socket.Error? in
                try await Self.connected(io: io) { server, _ in
                    readiness.yield()
                    return await Self.read(server)
                }
            }
            for await _ in ready { break }
            try await Task.sleep(for: .milliseconds(100))
            let clock = ContinuousClock()
            let start = clock.now
            reading.cancel()
            let error = try await reading.value
            let elapsed = start.duration(to: clock.now)

            #expect(error == .cancelled, "The read ends with the typed cancellation error.")
            #expect(elapsed < .seconds(1), "The read ends at the cancellation, not later.")
        }

        static func read(
            _ client: borrowing Socket.Handle,
            io: IO<Socket.Capabilities>
        ) async -> Socket.Error? {
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 16, alignment: 1)
            defer { unsafe buffer.deallocate() }
            do throws(Socket.Error) {
                _ = unsafe try await io.read(from: client, into: buffer)
                return nil
            } catch {
                return error
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a deadline ends a read on a blocking descriptor with timeout`() async throws {
            let executor = Thread.Executor(mode: .serial)
            defer { executor.shutdown() }
            let io = IO<Socket.Capabilities>.blocking(on: executor, timeout: .milliseconds(100))

            let (error, elapsed) = try await Self.connected(io: io) { _, client in
                let clock = ContinuousClock()
                let start = clock.now
                let error = await Self.read(client, io: io)
                return (error, start.duration(to: clock.now))
            }

            #expect(error == .timeout, "A read of a descriptor in blocking mode ends at its deadline.")
            #expect(elapsed < .seconds(1), "The read ends at its deadline, not later.")
        }

        @Test(.timeLimit(.minutes(1)))
        func `cancelling the task ends a read on a blocking descriptor with cancelled`() async throws {
            let executor = Thread.Executor(mode: .serial)
            defer { executor.shutdown() }
            let io = IO<Socket.Capabilities>.blocking(on: executor)
            let (ready, readiness) = AsyncStream<Void>.makeStream()

            let reading = Task { () async throws -> Socket.Error? in
                try await Self.connected(io: io) { _, client in
                    readiness.yield()
                    return await Self.read(client, io: io)
                }
            }
            for await _ in ready { break }
            try await Task.sleep(for: .milliseconds(100))
            reading.cancel()
            let error = try await reading.value

            #expect(error == .cancelled, "A read of a descriptor in blocking mode ends at the cancellation.")
        }

        @Test
        func `a deadline ends a blocked read with timeout`() async throws {
            let executor = Thread.Executor(mode: .serial)
            defer { executor.shutdown() }
            let io = IO<Socket.Capabilities>.blocking(on: executor, timeout: .milliseconds(100))

            let (error, elapsed) = try await Self.connected(io: io) { server, _ in
                let clock = ContinuousClock()
                let start = clock.now
                let error = await Self.read(server)
                return (error, start.duration(to: clock.now))
            }

            #expect(error == .timeout, "The read ends with the typed timeout error.")
            #expect(elapsed >= .milliseconds(100), "The read waits until its deadline.")
            #expect(elapsed < .seconds(1), "The read ends at its deadline, not later.")
        }
    }
#endif
