#if Blocking
    import IO
    import Kernel
    import Socket_Blocking
    import Span
    import Testing
    import Thread

    extension Socket.TCP.Listener.Test {
        @Suite
        struct `Accept On Different IO` {}
    }

    extension Socket.TCP.Listener.Test.`Accept On Different IO` {

        @Test
        func
            `accept(io:) homes the accepted connection's byte-level IO on the supplied IO rather than the listener's own IO`()
            async throws
        {

            let listenerExecutor = Thread.Executor(mode: .serial)
            let acceptExecutor = Thread.Executor(mode: .serial)
            let clientExecutor = Thread.Executor(mode: .serial)
            defer {
                listenerExecutor.shutdown()
                acceptExecutor.shutdown()
                clientExecutor.shutdown()
            }

            let listenerIO = IO<Socket.Capabilities>.blocking(on: listenerExecutor)
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: listenerIO
            )
            let port = try await listener.port()

            let marker = ReadMarker()
            let acceptIO = markedIO(wrapping: .blocking(on: acceptExecutor), marker: marker)

            let payload: [UInt8] = [0x41, 0x42, 0x43, 0x44]

            try await withThrowingDiscardingTaskGroup { group in

                group.addTask {
                    let connection = try await listener.accept(io: acceptIO)

                    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1024, alignment: 1)
                    defer { unsafe buffer.deallocate() }

                    _ = unsafe try await connection.read(into: buffer)
                    await connection.close()
                }

                group.addTask {
                    let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
                    try POSIX.Kernel.Socket.Connect.connect(
                        socket,
                        address: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port)
                    )
                    let clientIO = IO<Socket.Capabilities>.blocking(on: clientExecutor)
                    let descriptor = try await clientIO.open(consume socket)

                    let writeBuffer = UnsafeMutableRawBufferPointer.allocate(
                        byteCount: payload.count,
                        alignment: 1
                    )
                    defer { unsafe writeBuffer.deallocate() }
                    for (i, byte) in payload.enumerated() { unsafe writeBuffer[i] = byte }
                    _ = unsafe try await clientIO.write(
                        to: descriptor,
                        from: UnsafeRawBufferPointer(writeBuffer)
                    )

                    await clientIO.close(consume descriptor)
                }
            }

            let fired = await marker.wasHit
            #expect(
                fired,
                "accept(io:) must route the accepted connection's capabilities through the explicitly supplied IO, not the listener's own IO.Kernel."
            )
        }
    }

    private actor ReadMarker {
        private(set) var wasHit = false
    }

    extension ReadMarker {
        func hit() { wasHit = true }
    }

    private func markedIO(
        wrapping inner: IO<Socket.Capabilities>,
        marker: ReadMarker
    ) -> IO<Socket.Capabilities> {
        let capabilities = Socket.Capabilities(
            open: inner.capabilities.open,
            read: { handle, buffer throws(Socket.Error) -> Cardinal in
                await marker.hit()
                return try await inner.capabilities.read(handle, &buffer)
            },
            write: inner.capabilities.write,
            close: inner.capabilities.close,
            accept: inner.capabilities.accept,
            connect: inner.capabilities.connect,
            send: inner.capabilities.send,
            receive: inner.capabilities.receive
        )
        return IO(capabilities: capabilities, runner: inner.runner)
    }
#endif
