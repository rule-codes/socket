#if !os(Windows)
    import Byte
    import Clock_Concurrency
    import Kernel
    import Kernel_Event
    import Pair
    import Socket
    import Stream
    import Stream_Test_Support
    import Testing

    @Suite(.timeLimit(.minutes(1)))
    struct `Socket Tests` {
        typealias Pair = Stream.Laws.Pair<Socket.Reader, Socket.Writer>

        static func tcp() async throws(Socket.Failure) -> Pair {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), events: events)
            guard let address = try listener.address else { throw .right(.notConnected) }
            let first = try await Socket.connect(to: address, on: events)
            let second = try await listener.accept()
            await listener.close()
            return Pair(first: first, second: second.connection)
        }

        static func kind(_ failure: Socket.Failure) -> Stream.Laws.Kind {
            switch failure {
            case .left(.cancelled): .cancelled
            case .right(.writeClosed), .right(.platform(.ECONNRESET)): .closed
            default: .other
            }
        }

        static func pair() async throws(Socket.Failure) -> Pair {
            let pair = try await Socket.pair(on: Kernel.Event.Actor.shared())
            return Pair(first: pair.first, second: pair.second)
        }

        static func traits(refuses: Bool) -> Stream.Laws.Traits<Socket.Reader, Socket.Writer> {
            .init(tellsCut: false, stall: 1 << 24, readerCloseBreaksWriter: refuses, read: kind, write: kind)
        }

        #if canImport(Darwin)
            static let tcpRefuses = true
            static let unixRefuses = false
        #else
            static let tcpRefuses = false
            static let unixRefuses = true
        #endif

        @Test
        func `TCP keeps every law of a stream`() async {
            let violations = await Stream.Laws.violations(traits: Self.traits(refuses: Self.tcpRefuses), of: Self.tcp)
            #expect(violations.isEmpty, "\(violations)")
        }

        @Test
        func `a pair keeps every law of a stream`() async {
            let violations = await Stream.Laws.violations(traits: Self.traits(refuses: Self.unixRefuses), of: Self.pair)
            #expect(violations.isEmpty, "\(violations)")
        }

        @Test
        func `IPv6 connects and gives the peer's address`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv6(.loopback(port: 0)), events: events)
            let address = try #require(try listener.address)
            let client = try await Socket.connect(to: address, on: events)
            let accepted = try await listener.accept()
            #expect(accepted.peer?.family == .inet6)
            await client.close()
        }

        @Test
        func `a Unix path connects, and its file stays until it is removed`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let path = "/tmp/socket-\(UInt64.random(in: 0 ... .max))"
            let address = Socket.Address.unix(try Kernel.Socket.Address.Unix(path: path))
            let listener = try await Socket.Listener(on: address, events: events)
            var client = try await Socket.connect(to: address, on: events)
            var accepted = try await listener.accept()
            try await client.writer.write([Byte(bitPattern: 9)].span)
            let got = try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8)
            #expect(got.bytes == [Byte(bitPattern: 9)])
            await listener.close()
            await #expect(throws: Socket.Failure.right(.platform(.EADDRINUSE))) {
                _ = try await Socket.Listener(on: address, events: events)
            }
        }

        @Test
        func `a port where nobody listens refuses`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), events: events)
            let address = try #require(try listener.address)
            await listener.close()
            await #expect(throws: Socket.Failure.right(.platform(.ECONNREFUSED))) {
                _ = try await Socket.connect(to: address, on: events)
            }
        }

        @Test
        func `a cancelled accept throws, and the next accept gets the connection`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), events: events)
            let address = try #require(try listener.address)
            await #expect(throws: Clock.Interruption<Socket.Failure>.expired(.left(.cancelled))) {
                try await ContinuousClock().within(.milliseconds(20)) { () async throws(Socket.Failure) in
                    _ = try await listener.accept()
                }
            }
            var client = try await Socket.connect(to: address, on: events)
            try await client.writer.write([Byte(bitPattern: 3)].span)
            var accepted = try await listener.accept()
            let got = try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8)
            #expect(got.bytes == [Byte(bitPattern: 3)])
        }

        @Test
        func `several tasks accept on one listener, each connection once`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), events: events)
            let address = try #require(try listener.address)
            let total = try await withThrowingTaskGroup(of: Int.self) { group in
                for _ in 0..<4 {
                    group.addTask {
                        var sum = 0
                        for _ in 0..<25 {
                            var accepted = try await listener.accept()
                            sum += Int(try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 1).bytes[0].underlying)
                        }
                        return sum
                    }
                }
                for index in 0..<100 {
                    group.addTask {
                        let client = try await Socket.connect(to: address, on: events)
                        try await client.writer.finish([Byte(bitPattern: UInt8(index))].span, ())
                        return 0
                    }
                }
                return try await group.reduce(0, +)
            }
            #expect(total == 4950)
        }

        @Test
        func `a datagram arrives whole, empty, or cut to the room, and says which`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let one = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), events: events)
            let other = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), events: events)
            let address = try #require(try other.address)
            for (sent, received, cut) in [(3, 3, false), (0, 0, false), (9, 4, true)] {
                try await one.send([Byte](repeating: Byte(bitPattern: 1), count: sent).span, to: address)
                let buffer = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 4)
                defer { unsafe buffer.deallocate() }
                var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
                let got = try await other.receive(into: &output)
                let count = unsafe output.finalize(for: buffer)
                #expect(count == received)
                #expect(got.isTruncated == cut)
                #expect(got.peer?.family == .inet)
            }
        }
    }
#endif
