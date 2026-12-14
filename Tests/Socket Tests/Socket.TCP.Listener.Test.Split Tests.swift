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
        struct Split {}
    }

    extension Socket.TCP.Listener.Test.Split {

        static let size = 4 << 20

        static let chunk = 64 << 10

        @Test(
            arguments: Socket.TCP.Listener.Test.Strategy.available
        )
        func `one task reads while another writes on one TCP connection`(
            strategy: Socket.TCP.Listener.Test.Strategy
        ) async throws {
            let serverIO = try IO<Socket.Capabilities>.events()
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: serverIO
            )
            let port = try await listener.port()
            async let echoed: Int = Self.echo(listener)

            var connection = try await Socket.TCP.Connection.connect(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port),
                io: await strategy.makeIO()
            )
            let (started, start) = AsyncStream<Void>.makeStream()
            let (read, written) = try await connection.split(
                reading: { reader throws(Socket.Error) in
                    start.yield()
                    start.finish()
                    return try await Self.drain(reader)
                },
                writing: { writer throws(Socket.Error) in
                    for await _ in started {}
                    let count = try await Self.fill(writer)
                    try writer.shutdown()
                    return count
                }
            )
            await connection.close()

            #expect(written == Self.size, "The write half wrote the whole payload.")
            #expect(read.count == Self.size, "The read half read the whole echo while the write half wrote.")
            #expect(read.intact, "The read half read the bytes in the order the write half wrote them.")
            #expect(try await echoed == Self.size, "The peer echoed every byte it read.")
            await serverIO.runner.shutdown()
        }

        @Test(
            arguments: Socket.TCP.Listener.Test.Strategy.available
        )
        func `one task reads while another writes on one connected UDP socket`(
            strategy: Socket.TCP.Listener.Test.Strategy
        ) async throws {
            let peerIO = try IO<Socket.Capabilities>.events()
            let local = try await Socket.UDP.Endpoint.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: await strategy.makeIO()
            )
            let localPort = try local.port()
            let (ports, publish) = AsyncStream<UInt16>.makeStream()
            async let reflected: [UInt8] = Self.reflect(io: peerIO, to: localPort, publish: publish)
            var peerPort: UInt16 = 0
            for await port in ports { peerPort = port }

            var connection = try await local.connect(to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: peerPort))
            let payload: [UInt8] = [0x53, 0x50, 0x4C, 0x49, 0x54]
            let (started, start) = AsyncStream<Void>.makeStream()
            let (received, sent) = try await connection.split(
                reading: { reader throws(Socket.Error) in
                    start.yield()
                    start.finish()
                    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
                    defer { unsafe buffer.deallocate() }
                    var output = unsafe Span<Byte>.Output(
                        buffer: buffer.assumingMemoryBound(to: Byte.self),
                        initializedCount: 0
                    )
                    let count = Int(bitPattern: try await reader.read(into: &output))
                    return (0..<count).map { unsafe buffer[$0] }
                },
                writing: { writer throws(Socket.Error) in
                    for await _ in started {}
                    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: payload.count, alignment: 1)
                    defer { unsafe buffer.deallocate() }
                    unsafe buffer.copyBytes(from: payload)
                    let bytes = unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(buffer))
                    return Int(bitPattern: try await writer.write(from: bytes))
                }
            )
            await connection.close()

            #expect(sent == payload.count, "The write half sent the whole datagram.")
            #expect(try await reflected == payload, "The peer received the datagram the write half sent.")
            #expect(received == payload, "The read half received the datagram the peer sent back.")
            await peerIO.runner.shutdown()
        }
    }

    extension Socket.TCP.Listener.Test.Split {

        static func echo(_ listener: Socket.TCP.Listener) async throws(Socket.Error) -> Int {
            let connection = try await listener.accept()
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: chunk, alignment: 1)
            defer { unsafe buffer.deallocate() }
            var total = 0
            while true {
                let count = unsafe try await connection.read(into: buffer)
                guard count > 0 else { break }
                total += count
                var offset = 0
                while offset < count {
                    let rest = unsafe UnsafeRawBufferPointer(rebasing: buffer[offset..<count])
                    offset += unsafe try await connection.write(from: rest)
                }
            }
            try connection.shutdown(how: .write)
            await connection.close()
            return total
        }

        static func reflect(
            io: IO<Socket.Capabilities>,
            to port: UInt16,
            publish: AsyncStream<UInt16>.Continuation
        ) async throws(Socket.Error) -> [UInt8] {
            let endpoint = try await Socket.UDP.Endpoint.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let own = try endpoint.port()
            let connection = try await endpoint.connect(to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port))
            publish.yield(own)
            publish.finish()
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
            defer { unsafe buffer.deallocate() }
            var output = unsafe Span<Byte>.Output(
                buffer: buffer.assumingMemoryBound(to: Byte.self),
                initializedCount: 0
            )
            let count = Int(bitPattern: try await connection.read(into: &output))
            let datagram = unsafe UnsafeRawBufferPointer(start: buffer.baseAddress, count: count)
            _ = try await connection.write(from: unsafe Span<Byte>(_unsafeBytes: datagram))
            await connection.close()
            return (0..<count).map { unsafe buffer[$0] }
        }

        static func fill(_ writer: borrowing Socket.Writer) async throws(Socket.Error) -> Int {
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: chunk, alignment: 1)
            defer { unsafe buffer.deallocate() }
            var written = 0
            while written < size {
                let count = min(chunk, size - written)
                for index in 0..<count {
                    unsafe buffer[index] = UInt8(truncatingIfNeeded: (written + index) % 251)
                }
                var offset = 0
                while offset < count {
                    let rest = unsafe UnsafeRawBufferPointer(rebasing: buffer[offset..<count])
                    offset += Int(bitPattern: try await writer.write(from: unsafe Span<Byte>(_unsafeBytes: rest)))
                }
                written += count
            }
            return written
        }

        static func drain(_ reader: borrowing Socket.Reader) async throws(Socket.Error) -> (count: Int, intact: Bool) {
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: chunk, alignment: 1)
            defer { unsafe buffer.deallocate() }
            var total = 0
            var intact = true
            while true {
                var output = unsafe Span<Byte>.Output(
                    buffer: buffer.assumingMemoryBound(to: Byte.self),
                    initializedCount: 0
                )
                let count = Int(bitPattern: try await reader.read(into: &output))
                guard count > 0 else { return (total, intact) }
                for index in 0..<count where unsafe buffer[index] != UInt8(truncatingIfNeeded: (total + index) % 251) {
                    intact = false
                }
                total += count
            }
        }
    }
#endif
