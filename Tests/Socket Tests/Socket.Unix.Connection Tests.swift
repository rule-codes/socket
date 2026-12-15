#if Blocking && Event
    import IO
    import Kernel
    import Kernel_File
    import Socket_Blocking
    import Socket_Event
    import Testing

    extension Socket.Unix.Connection {

        @Suite(.serialized, .timeLimit(.minutes(1)))
        struct Test {}
    }

    extension Socket.Unix.Connection.Test {

        @Test(
            arguments: Socket.TCP.Listener.Test.Strategy.available
        )
        func `connect() to a Unix-domain listener carries bytes both ways per IO strategy`(
            strategy: Socket.TCP.Listener.Test.Strategy
        ) async throws {
            let address = try Kernel.Socket.Address.Unix(path: Self.path(strategy))
            _ = Self.remove(address.path)
            let io = await strategy.makeIO()
            let listener = try await Socket.Unix.Listener.bound(to: address, io: io)

            let sent: [UInt8] = [0x50, 0x47, 0x53, 0x51, 0x4C]
            let answer: [UInt8] = [0x52, 0x00, 0x00, 0x00, 0x08]

            async let served: [UInt8] = serve(listener: listener, response: answer)
            async let received: [UInt8] = request(
                address: address,
                io: await strategy.makeIO(),
                payload: sent
            )

            let (server, client) = try await (served, received)

            #expect(server == sent, "The listener read the bytes the client wrote.")
            #expect(client == answer, "The client read the bytes the listener wrote.")
            #expect(Self.remove(address.path), "The socket file was removed after the test.")
        }
    }

    extension Socket.Unix.Connection.Test {

        static func path(_ strategy: Socket.TCP.Listener.Test.Strategy) -> Swift.String {
            "/tmp/socket-unix-\(Kernel.Process.ID.current)-\(strategy).sock"
        }

        static func remove(_ path: Swift.String) -> Bool {
            do {
                try Path.scope(path) { borrowed in
                    try Kernel.File.Delete.delete(borrowed)
                }
                return true
            } catch {
                return false
            }
        }
    }

    private func serve(
        listener: Socket.Unix.Listener,
        response: [UInt8]
    ) async throws(Socket.Error) -> [UInt8] {
        let connection = try await listener.accept()
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe buffer.deallocate() }
        let count = unsafe try await connection.read(into: buffer)
        _ = try await write(response, to: connection)
        await connection.close()
        return (0..<count).map { unsafe buffer[$0] }
    }

    private func request(
        address: Kernel.Socket.Address.Unix,
        io: IO<Socket.Capabilities>,
        payload: [UInt8]
    ) async throws(Socket.Error) -> [UInt8] {
        let connection = try await Socket.Unix.Connection.connect(to: address, io: io)
        _ = try await write(payload, to: connection)
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe buffer.deallocate() }
        let count = unsafe try await connection.read(into: buffer)
        await connection.close()
        return (0..<count).map { unsafe buffer[$0] }
    }

    private func write(
        _ bytes: [UInt8],
        to connection: borrowing Socket.Unix.Connection
    ) async throws(Socket.Error) -> Int {
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count, alignment: 1)
        defer { unsafe buffer.deallocate() }
        for (index, byte) in bytes.enumerated() { unsafe buffer[index] = byte }
        return unsafe try await connection.write(from: UnsafeRawBufferPointer(buffer))
    }
#endif
