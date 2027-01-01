#if Event && Blocking && !os(Windows)
    import Byte
    import Cardinal
    import IO
    import Kernel
    import Socket
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Thread_Lease

    @Suite(.hang)
    struct `Socket.Half Tests` {

        @Test
        func `every close waits for the close of the back end`() async throws {
            let log = Socket.Capabilities.Log()
            let live = try IO<Socket.Capabilities>.platform().capabilities
            let io = try Socket.Capabilities.events(close: { handle in
                await live.close(handle)
                log("close")
            })
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            await listener.close()
            #expect(log.entries.count == 1)
            let pair = try await Socket.pair(io: io)
            try await pair.second.writer.finish([Byte(bitPattern: 1)].span, ())
            #expect(log.entries.count == 2)
            await pair.first.reader.close()
            #expect(log.entries.count == 3)
            await pair.first.writer.close()
            #expect(log.entries.count == 4)
            await pair.second.reader.close()
            #expect(log.entries.count == 5)
            let endpoint = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            await endpoint.close()
            #expect(log.entries.count == 6)
        }

        @Test
        func `a back end that lends nothing refuses a lease`() async throws {
            var pair = try await Socket.pair(io: try Socket.Capabilities.events())
            await #expect(throws: Socket.Failure.right(.platform(.notSupported))) { _ = try await pair.first.reader.lease() }
        }
    }
#endif
