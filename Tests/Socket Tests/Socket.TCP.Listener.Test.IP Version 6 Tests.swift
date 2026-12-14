#if Blocking && Event
    import IO
    import Kernel
    import Socket_Blocking
    import Socket_Event
    import Span
    import Testing
    import Thread_Event

    extension Socket.TCP.Listener.Test {
        @Suite
        struct `IP Version 6` {}
    }

    extension Socket.TCP.Listener.Test.`IP Version 6` {
        @Test(
            arguments: Socket.TCP.Listener.Test.Strategy.available
        )
        func `single connection echoes payload round-trip over ::1 per IO strategy`(
            strategy: Socket.TCP.Listener.Test.Strategy
        ) async throws {
            let (_, listener) = try await makeIPv6Server(strategy)
            let clientIO = await strategy.makeIO()
            let port = try await listener.port()

            let payload: [UInt8] = [0x01, 0x23, 0x45, 0x67, 0x89]

            async let serverEchoed: [UInt8] = serverSideEcho(listener: listener)
            async let clientReceived: [UInt8] = clientSideRoundTrip(
                io: clientIO,
                port: port,
                payload: payload
            )

            let (server, client) = try await (serverEchoed, clientReceived)

            #expect(server == payload, "Server saw the payload the client sent.")
            #expect(client == payload, "Client saw its own payload echoed back.")
        }
    }

    private func makeIPv6Server(
        _ strategy: Socket.TCP.Listener.Test.Strategy
    ) async throws(Socket.Error) -> (IO<Socket.Capabilities>, Socket.TCP.Listener) {
        let io = await strategy.makeIO()
        let listener = try await Socket.TCP.Listener.bound(
            to: POSIX.Kernel.Socket.Address.IPv6.loopback(port: 0),
            io: io
        )
        return (io, listener)
    }

    private func serverSideEcho(listener: Socket.TCP.Listener) async throws(Socket.Error) -> [UInt8] {
        let connection = try await listener.accept()

        let buffer = UnsafeMutableRawBufferPointer.allocate(
            byteCount: 1024,
            alignment: 1
        )
        defer { unsafe buffer.deallocate() }

        let readCount = unsafe try await connection.read(
            into: buffer
        )

        let payloadSlice = unsafe UnsafeRawBufferPointer(
            start: buffer.baseAddress,
            count: readCount
        )
        _ = unsafe try await connection.write(from: payloadSlice)

        await connection.close()

        var bytes: [UInt8] = []
        bytes.reserveCapacity(readCount)
        for i in (0..<readCount) { bytes.append(unsafe buffer[i]) }
        return bytes
    }

    private func clientSideRoundTrip(
        io: IO<Socket.Capabilities>,
        port: UInt16,
        payload: [UInt8]
    ) async throws(Socket.Error) -> [UInt8] {
        let connection = try await Socket.TCP.Connection.connect(
            to: POSIX.Kernel.Socket.Address.IPv6.loopback(port: port),
            io: io
        )

        let writePtr = UnsafeMutableRawBufferPointer.allocate(
            byteCount: payload.count,
            alignment: 1
        )
        defer { unsafe writePtr.deallocate() }
        for (i, byte) in payload.enumerated() {
            unsafe writePtr[i] = byte
        }
        _ = unsafe try await connection.write(from: UnsafeRawBufferPointer(writePtr))

        let readPtr = UnsafeMutableRawBufferPointer.allocate(
            byteCount: 1024,
            alignment: 1
        )
        defer { unsafe readPtr.deallocate() }
        let readCount = unsafe try await connection.read(into: readPtr)

        await connection.close()

        var bytes: [UInt8] = []
        bytes.reserveCapacity(readCount)
        for i in (0..<readCount) { bytes.append(unsafe readPtr[i]) }
        return bytes
    }
#endif
