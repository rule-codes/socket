#if Completion && os(Linux)
    import IO
    import Kernel
    import Linux_Kernel
    import Linux_Kernel_Memory_Standard
    import Span
    import Testing
    import Thread_Completion

    @testable import Socket_Completion

    extension Socket.Completion.Test {

        final class Client: Sendable {

            let descriptor: POSIX.Kernel.Descriptor

            init(port: UInt16) throws {
                let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
                try POSIX.Kernel.Socket.Connect.connect(
                    socket,
                    address: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port)
                )
                self.descriptor = socket
            }
        }

        static func write(_ bytes: [UInt8], to descriptor: borrowing POSIX.Kernel.Descriptor) throws {
            _ = try bytes.withUnsafeBytes { raw in
                unsafe try POSIX.Kernel.IO.Write.write(descriptor, from: raw)
            }
        }

        static func bytes(of lease: borrowing POSIX.Kernel.Lease) -> [UInt8] {
            let span = lease.span
            var bytes: [UInt8] = []
            for index in span.indices {
                bytes.append(UInt8(span[index]))
            }
            return bytes
        }

        static func actor(of io: IO<Socket.Capabilities>) throws -> POSIX.Kernel.Completion.Actor {
            try #require(io.runner.actor as? POSIX.Kernel.Completion.Actor)
        }

        static func pair(
            _ io: IO<Socket.Capabilities>,
            _ body: (Client, borrowing Socket.TCP.Connection) async throws -> Void
        ) async throws {
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let client = try Client(port: try await listener.port())
            let server = try await listener.accept()
            do {
                try await body(client, server)
            } catch {
                await server.close()
                throw error
            }
            await server.close()
        }

        static func count(_ lease: consuming POSIX.Kernel.Lease?) -> Int? {
            switch consume lease {
            case .some(let lease): return lease.count
            case .none: return nil
            }
        }

        static func lease(
            _ lease: consuming POSIX.Kernel.Lease?
        ) -> [UInt8]? {
            switch consume lease {
            case .some(let lease): return bytes(of: lease)
            case .none: return nil
            }
        }
    }

    extension Socket.Completion.Test {

        @Test(.timeLimit(.minutes(1)))
        func `n accepts cost one submission`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            let actor = try Self.actor(of: io)
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let port = try await listener.port()
            var clients: [Client] = []
            for _ in 0..<5 {
                clients.append(try Client(port: port))
            }

            let before = await actor.submissions
            let connections = listener.connections
            for _ in 0..<5 {
                switch try await connections.next() {
                case .some(let connection): await connection.close()
                case .none: Issue.record("the listener ended before its fifth connection")
                }
            }
            let after = await actor.submissions

            #expect(after == before + 1)
            clients.removeAll()
            await io.runner.shutdown()
        }

        @Test(.timeLimit(.minutes(1)))
        func `receives cost no submission while their series lasts and give the bytes as leases`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            let actor = try Self.actor(of: io)
            try await Self.pair(io) { client, server in
                let before = await actor.submissions
                for round in 0..<5 {
                    let message: [UInt8] = [UInt8(round), 1, 2, 3]
                    try Self.write(message, to: client.descriptor)
                    #expect(Self.lease(try await server.receive()) == message)
                }
                let after = await actor.submissions
                #expect(after == before + 1)
            }
            await io.runner.shutdown()
        }

        @Test(.timeLimit(.minutes(1)))
        func `a read into a small span keeps the rest of the lease for the next read`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            try await Self.pair(io) { client, server in
                try Self.write([1, 2, 3, 4, 5], to: client.descriptor)
                let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 2, alignment: 1)
                defer { unsafe buffer.deallocate() }
                var seen: [UInt8] = []
                while seen.count < 5 {
                    let count = unsafe try await server.read(into: buffer)
                    #expect(count > 0 && count <= 2)
                    for index in 0..<count {
                        seen.append(unsafe buffer[index])
                    }
                }
                #expect(seen == [1, 2, 3, 4, 5])

                try POSIX.Kernel.Socket.Shutdown.shutdown(client.descriptor, how: .write)
                let eof = unsafe try await server.read(into: buffer)
                #expect(eof == 0)
                #expect(Self.lease(try await server.receive()) == nil)
            }
            await io.runner.shutdown()
        }

        @Test(.timeLimit(.minutes(1)))
        func `cancelling an accept ends its submission in the kernel, and a later accept starts a new one`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            let actor = try Self.actor(of: io)
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let port = try await listener.port()

            let waiting = Task { () async -> Socket.Error? in
                do throws(Socket.Error) {
                    let connection = try await listener.accept()
                    await connection.close()
                    return nil
                } catch {
                    return error
                }
            }
            while await actor.submissions == 0 {
                await Task.yield()
            }
            waiting.cancel()
            #expect(await waiting.value == .cancelled)

            let before = await actor.submissions
            let client = try Client(port: port)
            switch try await listener.connections.next() {
            case .some(let connection): await connection.close()
            case .none: Issue.record("the listener ended before its connection")
            }
            #expect(await actor.submissions == before + 1)
            _ = client
            await io.runner.shutdown()
        }
    }

    #if !DEBUG
        extension Socket.Completion.Test {

            @Test(.timeLimit(.minutes(1)))
            func `a receive into a lease allocates nothing on a task that prefers the loop's executor`() async throws {
                let io = try await IO<Socket.Capabilities>.completion()
                let actor = try Self.actor(of: io)
                let listener = try await Socket.TCP.Listener.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: io
                )
                let client = try Client(port: try await listener.port())
                let calls = try await Task(executorPreference: actor.executor) { () async throws -> Cardinal in
                    let server = try await listener.accept()
                    _ = try await Self.allocations(receives: 10, from: server, client: client)
                    let calls = try await Self.allocations(receives: 1_000, from: server, client: client)
                    await server.close()
                    return calls
                }.value

                #expect(calls == .zero, "allocations in 1000 receives: \(calls)")
                await io.runner.shutdown()
            }

            static func allocations(
                receives rounds: Int,
                from server: borrowing Socket.TCP.Connection,
                client: Client
            ) async throws -> Cardinal {
                let byte: [UInt8] = [7]
                var calls: Cardinal = .zero
                for _ in 0..<rounds {
                    try Self.write(byte, to: client.descriptor)
                    let before = Linux.Memory.Allocation.Count.capture()
                    let count = Self.count(try await server.receive())
                    precondition(count == 1, "each round receives the one byte it wrote")
                    let after = Linux.Memory.Allocation.Count.capture()
                    calls += after.calls.subtract.saturating(before.calls)
                }
                return calls
            }
        }
    #endif
#endif
