#if Event && Blocking && (Completion || !os(Windows))
    import Byte
    import Clock_Concurrency
    #if canImport(Glibc)
        import Glibc
    #endif
    import IO
    import Kernel
    import Kernel_Event
    import Pair
    import Socket
    import Socket_Blocking
    #if Completion && (os(Linux) || os(Windows))
        import Socket_Completion
    #endif
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Thread
    import Thread_Event

    @Suite(.hang)
    struct `Socket Tests` {
        static let blocking = IO<Socket.Capabilities>.blocking()

        #if Completion && (os(Linux) || os(Windows))
            static let completion = Task { () async -> Result<IO<Socket.Capabilities>, Socket.Failure> in
                do throws(Socket.Failure) { return .success(try await .completion()) } catch { return .failure(error) }
            }
        #endif

        #if Completion && os(Linux)
            static let readiness = Task { () async -> Result<IO<Socket.Capabilities>, Socket.Failure> in
                do throws(Socket.Failure) { return .success(.completion(on: try actor())) } catch { return .failure(error) }
            }

            static func actor() throws(Socket.Failure) -> Kernel.Completion.Actor {
                do throws(Kernel.Completion.Error) { return try Kernel.Completion.Actor() } catch { throw .right(.platform(.ENOSYS)) }
            }
        #endif

        enum Backend: CaseIterable, Sendable {
            #if !os(Windows)
                case events
            #endif
            case blocking
            #if Completion && (os(Linux) || os(Windows))
                case completion
            #endif
            #if Completion && os(Linux)
                case readiness
            #endif

            static let allCases: [Self] = {
                #if os(Windows)
                    return [.blocking, .completion]
                #else
                    #if Completion && os(Linux)
                        if Kernel.IO.Uring.isSupported { return [.events, .blocking, .completion, .readiness] }
                    #endif
                    return [.events, .blocking]
                #endif
            }()

            var other: Self {
                #if os(Windows)
                    self == .blocking ? .completion : .blocking
                #else
                    self == .events ? .blocking : .events
                #endif
            }

            var io: IO<Socket.Capabilities> {
                get async throws(Socket.Failure) {
                    switch self {
                    #if !os(Windows)
                        case .events: return try .platform()
                    #endif

                    case .blocking: return `Socket Tests`.blocking

                    #if Completion && (os(Linux) || os(Windows))
                        case .completion: return try await `Socket Tests`.completion.value.get()
                    #endif

                    #if Completion && os(Linux)
                        case .readiness: return try await `Socket Tests`.readiness.value.get()
                    #endif
                    }
                }
            }

            var own: IO<Socket.Capabilities> {
                get async throws(Socket.Failure) {
                    switch self {
                    #if !os(Windows)
                        case .events: return try .events()
                    #endif

                    case .blocking: return .blocking()

                    #if Completion && (os(Linux) || os(Windows))
                        case .completion: return try await .completion()
                    #endif

                    #if Completion && os(Linux)
                        case .readiness:
                            let actor = try `Socket Tests`.actor()
                            return IO(
                                capabilities: IO<Socket.Capabilities>.completion(on: actor).capabilities,
                                runner: .init(actor: actor, shutdown: { await actor.shutdown() })
                            )
                    #endif
                    }
                }
            }
        }

        #if os(Windows)
            static let reset = Error::Error.Code.WSAECONNRESET
            static let refused = Error::Error.Code.WSAECONNREFUSED
        #else
            static let reset = Error::Error.Code.ECONNRESET
            static let refused = Error::Error.Code.ECONNREFUSED
        #endif

        typealias Pair = Stream.Laws.Pair<Socket.Reader, Socket.Writer>

        static func tcp(_ backend: Backend) async throws(Socket.Failure) -> Pair {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            guard let address = try listener.address else { throw .right(.notConnected) }
            let first = try await Socket.connect(to: address, io: io)
            let second = try await listener.accept()
            await listener.close()
            return Pair(first: first, second: second.connection)
        }

        static func kind(_ failure: Socket.Failure) -> Stream.Laws.Kind {
            switch failure {
            case .left(.cancelled): .cancelled
            case .right(.writeClosed), .right(.platform(reset)): .closed
            default: .other
            }
        }

        static func pair(_ backend: Backend) async throws(Socket.Failure) -> Pair {
            let pair = try await Socket.pair(io: await backend.io)
            return Pair(first: pair.first, second: pair.second)
        }

        static func traits(refuses: Bool) -> Stream.Laws.Traits<Socket.Reader, Socket.Writer> {
            .init(tellsCut: false, stall: 16_777_216, readerCloseBreaksWriter: refuses, read: kind, write: kind)
        }

        #if canImport(Darwin)
            static let tcpRefuses = true
            static let unixRefuses = false
        #else
            static let tcpRefuses = false
            static let unixRefuses = true
        #endif

        @Test(arguments: Backend.allCases)
        func `TCP keeps every law of a stream`(on backend: Backend) async {
            let violations = await Stream.Laws.violations(traits: Self.traits(refuses: Self.tcpRefuses), milliseconds: 60_000, of: { () async throws(Socket.Failure) in try await Self.tcp(backend) })
            #expect(violations.isEmpty, "\(violations)")
        }

        #if !os(Windows)
            @Test(arguments: Backend.allCases)
            func `a pair keeps every law of a stream`(on backend: Backend) async {
                let violations = await Stream.Laws.violations(
                    traits: Self.traits(refuses: Self.unixRefuses),
                    milliseconds: 60_000,
                    of: { () async throws(Socket.Failure) in try await Self.pair(backend) }
                )
                #expect(violations.isEmpty, "\(violations)")
            }
        #endif

        @Test(.enabled(if: `Socket Tests`.hasIPv6), arguments: Backend.allCases)
        func `IPv6 connects and gives the peer's address`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv6(.loopback(port: 0)), io: io)
            let address = try #require(try listener.address)
            let client = try await Socket.connect(to: address, io: io)
            let accepted = try await listener.accept()
            #expect(accepted.peer?.family == .inet6)
            await client.close()
        }

        #if !os(Windows)
            @Test(arguments: Backend.allCases)
            func `a Unix path connects, and its file stays until it is removed`(on backend: Backend) async throws {
                let io = try await backend.io
                let path = "/tmp/socket-\(UInt64.random(in: 0 ... .max))"
                let address = Socket.Address.unix(try Kernel.Socket.Address.Unix(path: .init(path)))
                let listener = try await Socket.Listener(on: address, io: io)
                var client = try await Socket.connect(to: address, io: io)
                var accepted = try await listener.accept()
                try await client.writer.write([Byte(bitPattern: 9)].span)
                let got = try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8)
                #expect(got.bytes == [Byte(bitPattern: 9)])
                try await accepted.connection.writer.write([Byte(bitPattern: 8)].span)
                #expect(try await Stream.Laws.read(once: &client.reader, maximum: 8).bytes == [Byte(bitPattern: 8)])
                await listener.close()
                await #expect(throws: Socket.Failure.right(.platform(.EADDRINUSE))) {
                    _ = try await Socket.Listener(on: address, io: io)
                }
            }
        #endif

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"), arguments: Backend.allCases)
        func `a write to a closed connection fails, and the process lives on`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            await accepted.connection.close()
            await listener.close()
            let bytes = [Byte](repeating: Byte(bitPattern: 1), count: 1024)
            var failure: Socket.Failure?
            for _ in 0..<200 where failure == nil {
                do throws(Socket.Failure) {
                    try await client.writer.write(bytes.span)
                } catch {
                    failure = error
                }
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(failure == .right(.writeClosed) || failure == .right(.platform(Self.reset)))
        }

        @Test(arguments: Backend.allCases)
        func `a connection closed over bytes nobody read resets its peer`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            try await client.writer.write([Byte](repeating: Byte(bitPattern: 1), count: 1).span)
            await accepted.connection.close()
            await listener.close()
            var failure: Socket.Failure?
            do throws(Socket.Failure) {
                try await client.writer.write([Byte(bitPattern: 1)].span)
            } catch {
                failure = error
            }
            #expect(failure == .right(.writeClosed) || failure == .right(.platform(Self.reset)))
        }

        @Test(arguments: Backend.allCases)
        func `a connection reset with nothing unread fails its peer's read`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            await accepted.connection.reset()
            await listener.close()
            var failure: Socket.Failure?
            do throws(Socket.Failure) {
                _ = try await Stream.Laws.read(once: &client.reader, maximum: 8)
            } catch {
                failure = error
            }
            #expect(failure == .right(.platform(Self.reset)))
        }

        @Test(arguments: Backend.allCases)
        func `a port where nobody listens refuses`(on backend: Backend) async throws {
            let io = try await backend.io
            await #expect(throws: Socket.Failure.right(.platform(Self.refused))) {
                _ = try await Socket.connect(to: Self.refusing, io: io)
            }
        }

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"), arguments: Backend.allCases)
        func `a cancelled accept throws, and the next accept gets the connection`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let address = try #require(try listener.address)
            await #expect(throws: Clock.Interruption<Socket.Failure>.expired(.left(.cancelled))) {
                try await ContinuousClock().within(.milliseconds(20)) { () async throws(Socket.Failure) in
                    _ = try await listener.accept()
                }
            }
            var client = try await Socket.connect(to: address, io: io)
            try await client.writer.write([Byte(bitPattern: 3)].span)
            var accepted = try await listener.accept()
            let got = try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8)
            #expect(got.bytes == [Byte(bitPattern: 3)])
        }

        static let refusing = Socket.Address.ipv4(.loopback(port: 1))

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"), arguments: Backend.allCases)
        func `the first address that answers wins, also when one refuses and one is silent`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let good = try #require(try listener.address)
            let silent = Socket.Address.ipv4(.init(address: try .init("192.0.2.1"), port: 9))
            let addresses = [Self.refusing, silent, good]
            let start = ContinuousClock.now
            var client = try await Socket.connect(toFirstOf: addresses, delay: .milliseconds(50), io: io)
            #expect(ContinuousClock.now - start < .seconds(5))
            try await client.writer.write([Byte(bitPattern: 3)].span)
            var accepted = try await listener.accept()
            #expect(try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8).bytes == [Byte(bitPattern: 3)])
        }

        @Test(arguments: Backend.allCases)
        func `the longest delay there is leaves the next address to the failure of the one before`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let address = try #require(try listener.address)
            let connection = try await Socket.connect(
                toFirstOf: [.ipv4(.loopback(port: 1)), address],
                delay: Duration(attoseconds: .max),
                io: io
            )
            #expect(Self.name(try connection.peer) == Self.name(address))
            await connection.close()
            await listener.close()
        }

        @Test(arguments: Backend.allCases)
        func `when no address answers, the failure of each one is told`(on backend: Backend) async throws {
            let io = try await backend.io
            let addresses = [Self.refusing, Self.refusing]
            do throws(Socket.Unreachable) {
                _ = try await Socket.connect(toFirstOf: addresses, io: io)
                Issue.record("connected")
            } catch {
                #expect(error.attempts.map(\.failure) == [.right(.platform(Self.refused)), .right(.platform(Self.refused))])
            }
            do throws(Socket.Unreachable) {
                _ = try await Socket.connect(toFirstOf: [], io: io)
                Issue.record("connected")
            } catch {
                #expect(error.attempts.isEmpty)
            }
        }

        @Test(arguments: Backend.allCases)
        func `several tasks accept on one listener, each connection once`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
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
                        let client = try await Socket.connect(to: address, io: io)
                        try await client.writer.finish([Byte(bitPattern: UInt8(index))].span, ())
                        return 0
                    }
                }
                return try await group.reduce(0, +)
            }
            #expect(total == 4950)
        }

        @Test(arguments: Backend.allCases)
        func `a datagram arrives whole, empty, or cut to the room, and says which`(on backend: Backend) async throws {
            let io = try await backend.io
            let one = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let other = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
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

        @Test(arguments: Backend.allCases)
        func `a datagram read without room is taken and told as cut`(on backend: Backend) async throws {
            let io = try await backend.io
            let one = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let other = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let address = try #require(try other.address)
            try await one.send([Byte(bitPattern: 1), Byte(bitPattern: 2)].span, to: address)
            try await one.send([Byte(bitPattern: 3)].span, to: address)
            var none = OutputSpan<Byte>()
            #expect(try await other.receive(into: &none).isTruncated)
            let next = try await Self.receive(other)
            #expect(next.bytes == [Byte(bitPattern: 3)])
            #expect(!next.datagram.isTruncated)
        }

        @Test(arguments: Backend.allCases)
        func `a read without room takes nothing and is no end`(on backend: Backend) async throws {
            var pair = try await Self.tcp(backend)
            try await pair.first.writer.write([Byte(bitPattern: 1)].span)
            var none = OutputSpan<Byte>()
            #expect(try await pair.second.reader.read(into: &none) == nil)
            #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 8).bytes == [Byte(bitPattern: 1)])
            await pair.first.writer.close()
            #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 8).bytes.isEmpty)
            #expect(try await pair.second.reader.read(into: &none) != nil)
        }

        @Test(arguments: Backend.allCases)
        func `a handle that another back end opened is refused by every operation`(on backend: Backend) async throws {
            let own = try await backend.io.capabilities
            let handle = Socket.Handle(Foreign())
            let bytes = [Byte(bitPattern: 1)]
            let address = Socket.Address.ipv4(.loopback(port: 1))
            let refused = Socket.Failure.right(.invalidDescriptor)
            await #expect(throws: refused) { try await own.connect(handle, address) }
            await #expect(throws: refused) { _ = try await own.accept(handle) }
            await #expect(throws: refused) {
                var none = OutputSpan<Byte>()
                _ = try await own.read(handle, &none)
            }
            await #expect(throws: refused) { _ = try await own.write(handle, bytes.span) }
            await #expect(throws: refused) {
                var none = OutputSpan<Byte>()
                _ = try await own.receive(handle, &none)
            }
            await #expect(throws: refused) { _ = try await own.send(handle, bytes.span, address) }
            #expect(throws: refused) { _ = try own.address(handle) }
            #expect(throws: refused) { _ = try own.peer(handle) }
            if let lease = own.lease { await #expect(throws: refused) { _ = try await lease(handle) } }
            own.end(handle, .both)
            await own.close(handle)
        }

        final class Foreign: Sendable {}

        #if !os(Windows)
            @Test(arguments: Backend.allCases)
            func `a descriptor that is no socket fails with the system's error`(on backend: Backend) async throws {
                let own = try await backend.io.capabilities
                let pipe = try ISO.`9945`.Kernel.Pipe.pipe()
                let handle = try await own.open(ISO.`9945`.Kernel.Descriptor.Duplicate.duplicate(pipe.write), .write)
                let bytes = [Byte(bitPattern: 1)]
                let address = Socket.Address.ipv4(.loopback(port: 1))
                let refused = Socket.Failure.right(.platform(.ENOTSOCK))
                await #expect(throws: refused) { try await own.connect(handle, address) }
                await #expect(throws: refused) { _ = try await own.accept(handle) }
                await #expect(throws: refused) { _ = try await own.write(handle, bytes.span) }
                await #expect(throws: refused) {
                    var none = OutputSpan<Byte>()
                    _ = try await own.receive(handle, &none)
                }
                await #expect(throws: refused) { _ = try await own.send(handle, bytes.span, address) }
                #expect(throws: refused) { _ = try own.address(handle) }
                #expect(throws: refused) { _ = try own.peer(handle) }
                own.end(handle, .read)
                await own.close(handle)
            }

            @Test(arguments: Backend.allCases)
            func `a descriptor that is not open is refused`(on backend: Backend) async throws {
                let own = try await backend.io.capabilities
                await #expect(throws: Socket.Failure.right(.invalidDescriptor)) { _ = try await own.open(.invalid, .read) }
            }

            @Test(arguments: Backend.allCases)
            func `an address in use is refused to a listener and to an endpoint`(on backend: Backend) async throws {
                let io = try await backend.io
                let used = Socket.Failure.right(.platform(.EADDRINUSE))
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let heard = try #require(try listener.address)
                await #expect(throws: used) { _ = try await Socket.Listener(on: heard, io: io) }
                let endpoint = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
                let bound = try #require(try endpoint.address)
                await #expect(throws: used) { _ = try await Socket.Endpoint(on: bound, io: io) }
                await listener.close()
                await endpoint.close()
            }
        #endif

        @Test(arguments: Backend.allCases)
        func `a listener's iterator gives the next accepted connection`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let client = try await Socket.connect(to: #require(try listener.address), io: io)
            if let accepted = try await listener.next() {
                #expect(accepted.peer?.family == .inet)
            } else {
                Issue.record("the iterator ended")
            }
            await client.close()
            await listener.close()
        }

        @Test(.enabled(if: `Socket Tests`.hasIPv6), arguments: Backend.allCases)
        func `a connected endpoint sends without an address and hears only its peer`(on backend: Backend) async throws {
            let io = try await backend.io
            let server = try await Socket.Endpoint(on: .ipv6(.loopback(port: 0)), io: io)
            let stranger = try await Socket.Endpoint(on: .ipv6(.loopback(port: 0)), io: io)
            let client = try await Socket.Endpoint(to: #require(try server.address), io: io)
            let address = try #require(try client.address)
            try await stranger.send([Byte(bitPattern: 9)].span, to: address)
            try await client.send([Byte(bitPattern: 1)].span)
            let request = try await Self.receive(server)
            #expect(request.bytes == [Byte(bitPattern: 1)])
            let peer = try #require(request.datagram.peer)
            try await server.send([Byte(bitPattern: 2)].span, to: peer)
            #expect(try await Self.receive(client).bytes == [Byte(bitPattern: 2)])
        }

        static func receive(
            _ endpoint: borrowing Socket.Endpoint
        ) async throws(Socket.Failure) -> (bytes: [Byte], datagram: Socket.Datagram) {
            let buffer = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 64)
            defer { unsafe buffer.deallocate() }
            var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
            let datagram = try await endpoint.receive(into: &output)
            let count = unsafe output.finalize(for: buffer)
            return (unsafe Array(buffer[..<count]), datagram)
        }

        @Test(arguments: Backend.allCases)
        func `one task receives on a connected endpoint while another sends on it`(on backend: Backend) async throws {
            let io = try await backend.io
            let server = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let client = try await Socket.Endpoint(to: #require(try server.address), io: io)
            let sent = (0..<32 as Range<UInt8>).map { Byte(bitPattern: $0) }
            let receiving = Task.immediate { () async throws -> [Byte] in
                var bytes: [Byte] = []
                for _ in sent.indices { bytes += try await Self.receive(client).bytes }
                return bytes
            }
            defer { receiving.cancel() }
            for byte in sent {
                try await client.send([byte].span)
                let request = try await Self.receive(server)
                try await server.send(request.bytes.span, to: #require(request.datagram.peer))
            }
            #expect(try await receiving.value == sent)
        }

        final class Served {
            var connection: Socket.Connection?

            init(_ connection: consuming Socket.Connection) {
                self.connection = consume connection
            }
        }

        #if !os(Windows)
            @Test
            func `a connection is registered once with the event driver, and its waits make no further driver call`() async throws {
                let counts = Socket.Counts()
                let actor = Kernel.Event.Actor(source: try counts.source())
                let io = IO<Socket.Capabilities>.events(on: actor)
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let address = try #require(try listener.address)
                let connections = 4
                let before = actor.hops

                for _ in 0..<connections {
                    var client = try await Socket.connect(to: address, io: io)
                    let accepted = try await listener.accept()
                    let served = Served(accepted.connection)
                    let echo = Task.immediate { () async throws in
                        guard var server = served.connection.take() else { return }
                        for _ in 0..<16 {
                            let bytes = try await Stream.Laws.read(once: &server.reader, maximum: 8).bytes
                            try await server.writer.write(bytes.span)
                        }
                        await server.close()
                    }
                    for round in 0..<16 as Range<UInt8> {
                        try await client.writer.write([Byte(bitPattern: round)].span)
                        #expect(try await Stream.Laws.read(once: &client.reader, maximum: 8).bytes == [Byte(bitPattern: round)])
                    }
                    try await echo.value
                    await client.close()
                }
                await listener.close()

                #expect(actor.hops.subtract.saturating(before) > .zero, "the connections waited on the actor")
                #expect(counts.add.load(ordering: .relaxed) == 1 + 2 * connections)
                #expect(counts.remove.load(ordering: .relaxed) == 1 + 2 * connections)
                #expect(counts.arm.load(ordering: .relaxed) == 0)
                #expect(counts.modify.load(ordering: .relaxed) == 0)
                await actor.shutdown()
            }
        #endif

        @Test(arguments: Backend.allCases)
        func `a connection may use another IO than its listener`(on backend: Backend) async throws {
            let io = try await backend.io
            let other = try await backend.other.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: other)
            var accepted = try await listener.accept(io: other)
            try await client.writer.write([Byte(bitPattern: 3)].span)
            #expect(try await Stream.Laws.read(once: &accepted.connection.reader, maximum: 8).bytes == [Byte(bitPattern: 3)])
        }

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"), arguments: Backend.allCases)
        func `an IO that shut down ends its waits and opens nothing, and its sockets still close`(on backend: Backend) async throws {
            let io = try await backend.own
            var pair = try await Socket.pair(io: io)
            let waiting = Task { () async -> Socket.Failure? in
                do throws(Socket.Failure) {
                    _ = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io).wait()
                    return nil
                } catch {
                    return error
                }
            }
            try await Task.sleep(for: .milliseconds(50))
            await io.runner.shutdown()
            await io.runner.shutdown()
            #expect(await waiting.value == .left(.shutdown))
            await #expect(throws: Socket.Failure.left(.shutdown)) {
                _ = try await Stream.Laws.read(once: &pair.first.reader, maximum: 8)
            }
            await #expect(throws: Socket.Failure.left(.shutdown)) { _ = try await Socket.pair(io: io) }
            await pair.first.close()
        }

        #if !os(Windows)
            @Test
            func `an IO on the caller's actor leaves that actor running`() async throws {
                let actor = try Kernel.Event.Actor()
                await IO<Socket.Capabilities>.events(on: actor).runner.shutdown()
                let pair = try await Socket.pair(io: .events(on: actor))
                await pair.first.close()
                await actor.shutdown()
            }
        #endif

        @Test
        func `a blocking wait ends at its timeout`() async throws {
            var pair = try await Socket.pair(io: .blocking(timeout: .milliseconds(30)))
            await #expect(throws: Socket.Failure.left(.timeout)) {
                _ = try await Stream.Laws.read(once: &pair.first.reader, maximum: 8)
            }
        }

        #if !os(Windows)
            @Test
            func `a round on ready sockets needs no switch to the event actor`() async throws {
                let actor = try Kernel.Event.Actor()
                var pair = try await Socket.pair(io: .events(on: actor))
                let before = actor.hops
                for _ in 0..<1000 {
                    try await pair.first.writer.write([Byte(bitPattern: 1)].span)
                    _ = try await Stream.Laws.read(once: &pair.second.reader, maximum: 8)
                }
                #expect(actor.hops.subtract.saturating(before) == .zero)
                await actor.shutdown()
            }
        #endif

        static func name(_ address: Socket.Address?) -> Swift.String {
            switch address {
            case .ipv4(let address): "ipv4 \(address.address) \(address.port)"
            case .ipv6(let address): "ipv6 \(address.segments) \(address.port)"
            case nil: "none"

            #if !os(Windows)
                case .unix(let address): "unix \(address.length)"
            #endif
            }
        }

        #if !os(Windows)
            static let unnamed = "unix \(Kernel.Socket.Address.Unix().length)"
        #endif

        static let hasIPv6: Bool = {
            do throws(Kernel.Socket.Error) {
                #if os(Windows)
                    try Microsoft.Windows32.Kernel.Socket.startup()
                    _ = try Microsoft.Windows32.Kernel.Socket.create(family: .inet6, type: .datagram)
                #else
                    _ = try Kernel.Socket.Create.create(domain: .inet6, kind: .datagram)
                #endif
                return true
            } catch {
                return false
            }
        }()

        static func ends(
            on bound: Socket.Address,
            io: IO<Socket.Capabilities>
        ) async throws {
            let listener = try await Socket.Listener(on: bound, io: io)
            let server = name(try listener.address)
            let client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            let own = name(try client.address)
            #expect(name(try client.peer) == server)
            #expect(name(try accepted.connection.address) == server)
            #expect(name(try accepted.connection.peer) == own)
            #expect(name(accepted.peer) == own)
            #if os(Windows)
                let isNamed = true
            #else
                let isNamed = bound.family != .unix
                if !isNamed { #expect(own == unnamed) }
            #endif
            if isNamed {
                #expect(own != server)
                #expect(own != "none")
            }
            await client.close()
            await listener.close()
        }

        @Test(arguments: Backend.allCases)
        func `each end of an IPv4 connection says its own address and that of its peer`(on backend: Backend) async throws {
            try await Self.ends(on: .ipv4(.loopback(port: 0)), io: await backend.io)
        }

        @Test(.enabled(if: `Socket Tests`.hasIPv6), arguments: Backend.allCases)
        func `each end of an IPv6 connection says its own address and that of its peer`(on backend: Backend) async throws {
            try await Self.ends(on: .ipv6(.loopback(port: 0)), io: await backend.io)
        }

        #if !os(Windows)
            @Test(arguments: Backend.allCases)
            func `each end of a Unix connection says both addresses, and the client has no name`(on backend: Backend) async throws {
                let path = "/tmp/socket-\(UInt64.random(in: 0 ... .max))"
                let address = Socket.Address.unix(try Kernel.Socket.Address.Unix(path: .init(path)))
                try await Self.ends(on: address, io: await backend.io)
            }
        #endif

        @Test(arguments: Backend.allCases)
        func `a reader and a writer split apart both say the two addresses`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let server = Self.name(try listener.address)
            let client = try await Socket.connect(to: #require(try listener.address), io: io)
            let own = Self.name(try client.address)
            let (read, written) = await client.concurrently(
                reading: { reader in
                    do throws(Socket.Failure) {
                        return [Self.name(try reader.address), Self.name(try reader.peer)]
                    } catch {
                        return ["\(error)"]
                    }
                },
                writing: { writer in
                    let names: [Swift.String]
                    do throws(Socket.Failure) {
                        names = [Self.name(try writer.address), Self.name(try writer.peer)]
                    } catch {
                        names = ["\(error)"]
                    }
                    await writer.close()
                    return names
                }
            )
            #expect(read == [own, server])
            #expect(written == [own, server])
            await listener.close()
        }

        @Test(arguments: Backend.allCases)
        func `a peer that closed is still named, and one that reset the connection is nothing`(on backend: Backend) async throws {
            let io = try await backend.io
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let server = Self.name(try listener.address)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            await accepted.connection.close()
            await listener.close()
            #expect(try await Stream.Laws.read(once: &client.reader, maximum: 8).bytes == [])
            #if canImport(Glibc)
                #expect(Self.name(try client.peer) == server)
            #else
                #expect([server, "none"].contains(Self.name(try client.peer)))
            #endif
            var failure: Socket.Failure?
            for _ in 0..<10_000 where failure == nil {
                do throws(Socket.Failure) {
                    try await client.writer.write([Byte(bitPattern: 1)].span)
                } catch {
                    failure = error
                }
            }
            #expect(failure != nil)
            #if os(Windows)
                #expect([server, "none"].contains(Self.name(try client.peer)))
            #else
                #expect(Self.name(try client.peer) == "none")
            #endif
        }

        @Test(arguments: Backend.allCases)
        func `an endpoint made for a peer names it, and a bound one has none`(on backend: Backend) async throws {
            let io = try await backend.io
            let server = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let client = try await Socket.Endpoint(to: #require(try server.address), io: io)
            #expect(Self.name(try client.peer) == Self.name(try server.address))
            #expect(Self.name(try server.peer) == "none")
        }

        #if !os(Windows)
            @Test
            func `capabilities of one's own answer for the address and the peer`() async throws {
                let actor = try Kernel.Event.Actor.shared()
                let live = IO<Socket.Capabilities>.events(on: actor).capabilities
                let address = Socket.Address.ipv4(.loopback(port: 7))
                let peer = Socket.Address.ipv4(.loopback(port: 9))
                let io = IO<Socket.Capabilities>(
                    capabilities: .init(
                        open: live.open,
                        connect: live.connect,
                        accept: live.accept,
                        read: live.read,
                        write: live.write,
                        receive: live.receive,
                        send: live.send,
                        address: { _ in address },
                        peer: { _ in peer },
                        end: live.end,
                        reset: live.reset,
                        close: live.close
                    ),
                    runner: IO<Socket.Capabilities>.events(on: actor).runner
                )
                let pair = try await Socket.pair(io: io)
                #expect(Self.name(try pair.first.address) == Self.name(address))
                #expect(Self.name(try pair.first.peer) == Self.name(peer))
                #expect(Self.name(try pair.first.writer.peer) == Self.name(peer))
                let endpoint = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
                #expect(Self.name(try endpoint.peer) == Self.name(peer))
            }
        #endif

        #if !os(Windows)
            @Test
            func `one operation is replaced alone, and a writer writes on after a short count`() async throws {
                let live = IO<Socket.Capabilities>.events(on: try .shared()).capabilities
                let io = IO<Socket.Capabilities>(
                    capabilities: .init(
                        open: live.open,
                        connect: live.connect,
                        accept: live.accept,
                        read: live.read,
                        write: { handle, bytes throws(Socket.Failure) in try await live.write(handle, bytes.extracting(first: 1)) },
                        receive: live.receive,
                        send: live.send,
                        address: live.address,
                        peer: live.peer,
                        end: live.end,
                        reset: live.reset,
                        close: live.close
                    ),
                    runner: IO<Socket.Capabilities>.events(on: try .shared()).runner
                )
                var pair = try await Socket.pair(io: io)
                let bytes = (1...5).map { Byte(bitPattern: $0) }
                try await pair.first.writer.write(bytes.span)
                #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 8).bytes == bytes)
            }
        #endif
    }

    extension Socket.Endpoint {

        consuming func wait() async throws(Socket.Failure) -> Bool {
            try await `Socket Tests`.receive(self).datagram.isTruncated
        }
    }

    #if os(Windows)
        extension Socket {

            static func pair(io: IO<Capabilities>) async throws(Failure) -> Pair<Connection, Connection> {
                let listener = try await Listener(on: .ipv4(.loopback(port: 0)), io: io)
                guard let address = try listener.address else { throw .right(.notConnected) }
                let first = try await connect(to: address, io: io)
                let second = try await listener.accept()
                await listener.close()
                return Pair(first, second.connection)
            }
        }
    #endif
#endif
