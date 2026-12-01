import IO_Kernel
import Kernel
import Sockets
import Span
import Testing

extension `Sockets.TCP.Listener Tests`.Tests {
    @Suite
    struct `Client Connect` {}
}

extension `Sockets.TCP.Listener Tests`.Tests.`Client Connect` {
    @Test(
        arguments: `Sockets.TCP.Listener Tests`.Tests.Strategy.allCases
    )
    func `connect() client echoes payload round-trip per IO strategy`(
        strategy: `Sockets.TCP.Listener Tests`.Tests.Strategy
    ) async throws {
        let (_, listener) = try await `Sockets.TCP.Listener Tests`.Tests.Strategy.makeServer(strategy)
        let clientIO = strategy.makeIO()
        let port = try await listener.port()

        let payload: [UInt8] = [0xC0, 0xDE, 0xF0, 0x0D]

        async let serverEchoed: [UInt8] = serverSideEcho(listener: listener)
        async let clientReceived: [UInt8] = clientConnectRoundTrip(
            io: clientIO,
            port: port,
            payload: payload
        )

        let (server, client) = try await (serverEchoed, clientReceived)

        #expect(server == payload, "Server saw the payload the client sent.")
        #expect(client == payload, "Client saw its own payload echoed back.")
    }
}

private func serverSideEcho(listener: Sockets.TCP.Listener) async throws -> [UInt8] {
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
    (0..<readCount).forEach { i in bytes.append(unsafe buffer[i]) }
    return bytes
}

private func clientConnectRoundTrip(
    io: IO<Sockets.Capabilities>,
    port: UInt16,
    payload: [UInt8]
) async throws -> [UInt8] {
    let connection = try await Sockets.TCP.Connection.connect(
        to: Kernel.Socket.Address.IPv4.loopback(port: port),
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
    (0..<readCount).forEach { i in bytes.append(unsafe readPtr[i]) }
    return bytes
}
