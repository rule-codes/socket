import Thread_Executor
import IO_Kernel
import Kernel
import Sockets
import Span
import Testing

extension Sockets.UDP.Endpoint {
    @Suite(.serialized)
    enum Test {}
}

extension Sockets.UDP.Endpoint.Test {
    @Suite
    struct `Datagram Round Trip` {}
}

extension Sockets.UDP.Endpoint.Test.`Datagram Round Trip` {
    @Test
    func `IPv4 datagram round-trips client to server and back to peer`() async throws {
        let serverIO = IO<Sockets.Capabilities>.blocking(on: Kernel.Thread.Executor(mode: .serial))
        let clientIO = IO<Sockets.Capabilities>.blocking()
        let server = try Sockets.UDP.Endpoint.bound(
            to: Kernel.Socket.Address.IPv4.loopback(port: 0),
            io: serverIO
        )
        let client = try Sockets.UDP.Endpoint.bound(
            to: Kernel.Socket.Address.IPv4.loopback(port: 0),
            io: clientIO
        )
        let serverPort = try server.port()

        let payload: [UInt8] = [0xD1, 0x5C, 0x0F, 0xFE]

        let sendPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: payload.count, alignment: 1)
        defer { unsafe sendPtr.deallocate() }
        for (i, byte) in payload.enumerated() { unsafe sendPtr[i] = byte }
        let sendSpan = unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(sendPtr))
        let sent = try await client.send(
            sendSpan,
            to: Kernel.Socket.Address.IPv4.loopback(port: serverPort)
        )
        #expect(Int(bitPattern: sent) == payload.count, "Client sent the whole datagram.")

        let recvPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe recvPtr.deallocate() }
        let (received, peer, peerLength) = unsafe try await server.receive(into: recvPtr)
        var serverBytes: [UInt8] = []
        serverBytes.reserveCapacity(received)
        (0..<received).forEach { i in serverBytes.append(unsafe recvPtr[i]) }
        #expect(serverBytes == payload, "Server received the datagram the client sent.")
        #expect(peer.family == .inet, "Reported sender address is IPv4.")

        let echoSlice = unsafe UnsafeRawBufferPointer(start: recvPtr.baseAddress, count: received)
        let echoSpan = unsafe Span<Byte>(_unsafeBytes: echoSlice)
        let echoed = try await server.send(echoSpan, to: peer, length: peerLength)
        #expect(Int(bitPattern: echoed) == payload.count, "Server echoed the whole datagram.")

        let clientRecvPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe clientRecvPtr.deallocate() }
        let (echoCount, _, _) = unsafe try await client.receive(into: clientRecvPtr)
        var clientBytes: [UInt8] = []
        clientBytes.reserveCapacity(echoCount)
        (0..<echoCount).forEach { i in clientBytes.append(unsafe clientRecvPtr[i]) }
        #expect(
            clientBytes == payload,
            "Client received its datagram echoed back to its peer address."
        )

        await server.close()
        await client.close()
    }

    @Test
    func `IPv6 datagram round-trips client to server and back to peer over ::1`() async throws {
        let serverIO = IO<Sockets.Capabilities>.blocking(on: Kernel.Thread.Executor(mode: .serial))
        let clientIO = IO<Sockets.Capabilities>.blocking()
        let server = try Sockets.UDP.Endpoint.bound(
            to: Kernel.Socket.Address.IPv6.loopback(port: 0),
            io: serverIO
        )
        let client = try Sockets.UDP.Endpoint.bound(
            to: Kernel.Socket.Address.IPv6.loopback(port: 0),
            io: clientIO
        )
        let serverPort = try server.port()

        let payload: [UInt8] = [0xFE, 0xED, 0xC0, 0xDE, 0x06]

        let sendPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: payload.count, alignment: 1)
        defer { unsafe sendPtr.deallocate() }
        for (i, byte) in payload.enumerated() { unsafe sendPtr[i] = byte }
        let sendSpan = unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(sendPtr))
        let sent = try await client.send(
            sendSpan,
            to: Kernel.Socket.Address.IPv6.loopback(port: serverPort)
        )
        #expect(Int(bitPattern: sent) == payload.count, "Client sent the whole datagram.")

        let recvPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe recvPtr.deallocate() }
        let (received, peer, peerLength) = unsafe try await server.receive(into: recvPtr)
        var serverBytes: [UInt8] = []
        serverBytes.reserveCapacity(received)
        (0..<received).forEach { i in serverBytes.append(unsafe recvPtr[i]) }
        #expect(serverBytes == payload, "Server received the datagram the client sent.")
        #expect(peer.family == .inet6, "Reported sender address is IPv6.")

        let echoSlice = unsafe UnsafeRawBufferPointer(start: recvPtr.baseAddress, count: received)
        let echoSpan = unsafe Span<Byte>(_unsafeBytes: echoSlice)
        let echoed = try await server.send(echoSpan, to: peer, length: peerLength)
        #expect(Int(bitPattern: echoed) == payload.count, "Server echoed the whole datagram.")

        let clientRecvPtr = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
        defer { unsafe clientRecvPtr.deallocate() }
        let (echoCount, _, _) = unsafe try await client.receive(into: clientRecvPtr)
        var clientBytes: [UInt8] = []
        clientBytes.reserveCapacity(echoCount)
        (0..<echoCount).forEach { i in clientBytes.append(unsafe clientRecvPtr[i]) }
        #expect(
            clientBytes == payload,
            "Client received its datagram echoed back to its peer address."
        )

        await server.close()
        await client.close()
    }
}
