#if Completion && os(Linux)
    import IO
    import Kernel
    import Span
    import Testing
    import Thread_Completion

    @testable import Socket_Completion

    extension Socket.Completion.Test {

        static func received(
            _ count: Int,
            on connection: borrowing Socket.TCP.Connection
        ) async throws(Socket.Error) -> [Byte] {
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: count, alignment: 1)
            defer { unsafe buffer.deallocate() }
            var total = 0
            while total < count {
                let read = unsafe try await connection.read(into: UnsafeMutableRawBufferPointer(rebasing: buffer[total...]))
                guard read > 0 else { break }
                total += read
            }
            return unsafe Array(buffer[..<total]).map { Byte($0) }
        }

        static func lent(
            _ size: Int,
            threshold: Memory.Address.Count
        ) async throws -> (sent: Int, received: [Byte], message: [Byte], notices: Cardinal) {
            let actor = try POSIX.Kernel.Completion.Actor()
            let group = POSIX.Kernel.Completion.Buffer.Group(1)
            try await actor.provide(group: group, count: 16, size: 16_384)
            await actor.pool(count: 1, size: Memory.Address.Count(UInt(size)))
            let io = IO<Socket.Capabilities>.completion(on: actor, group: group, threshold: threshold)

            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let port = try await listener.port()
            let client = try await Socket.TCP.Connection.connect(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port),
                io: io
            )
            let server = try await listener.accept(io: io)

            let message: [Byte] = (0..<size).map { Byte(UInt8(truncatingIfNeeded: $0 &* 13)) }
            var lease = try await actor.lease(minimum: Memory.Address.Count(UInt(size)))
            lease.fill { output in
                for byte in message { output.append(byte) }
            }
            let sent = try await Int(bitPattern: client.write(from: &lease))
            let notices = await actor.notices
            #expect(lease.count == size)
            lease.release()
            let received = try await Self.received(sent, on: server)

            await client.close()
            await server.close()
            await actor.shutdown()
            return (sent, received, message, notices)
        }

        @Test(.timeLimit(.minutes(1)))
        func `a lease at or above the threshold goes without a copy and comes back after the notice`() async throws {
            let result = try await Self.lent(65_536, threshold: 16_384)
            #expect(result.sent > 0)
            #expect(result.received == Array(result.message[..<result.sent]))
            #expect(result.notices == 1)
        }

        @Test(.timeLimit(.minutes(1)))
        func `a lease below the threshold is sent with a copy`() async throws {
            let result = try await Self.lent(4_096, threshold: 16_384)
            #expect(result.sent == 4_096)
            #expect(result.received == result.message)
            #expect(result.notices == 0)
        }
    }
#endif
