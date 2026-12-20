#if Event && Blocking && !os(Windows)
    import Byte
    import Cardinal
    import Clock_Concurrency
    import IO
    import Kernel
    import Socket
    import Socket_Blocking
    #if Completion && os(Linux)
        import Socket_Completion
    #endif
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Testing

    extension Socket {
        @Suite(.serialized, .timeLimit(.minutes(5)))
        struct Stress {
            static let connections = 200
            static let width = 32
            static let size = 3_000

            static func payload(_ seed: Int, _ count: Int) -> [Byte] {
                (0..<count).map { Byte(bitPattern: UInt8(truncatingIfNeeded: seed &+ $0 &* 31)) }
            }

            static func read(_ count: Int, from reader: inout Socket.Reader) async throws -> [Byte] {
                var bytes: [Byte] = []
                while bytes.count < count {
                    let part = try await Stream.Laws.read(once: &reader, maximum: Cardinal(UInt(count - bytes.count))).bytes
                    if part.isEmpty { break }
                    bytes += part
                }
                return bytes
            }

            static func connection(_ seed: Int, client: consuming Socket.Connection, server: consuming Socket.Accepted) async throws {
                let mine = payload(seed, 1 + seed % size)
                let theirs = payload(seed &+ 7, 1 + (seed &* 3) % size)
                let box = Box(server)
                let peer = Task { () async throws -> Bool in
                    let header = try await read(2, from: &box.accepted.connection.reader)
                    let seed = Int(header[0].underlying) | Int(header[1].underlying) << 8
                    let mine = payload(seed, 1 + seed % size)
                    let theirs = payload(seed &+ 7, 1 + (seed &* 3) % size)
                    try await box.accepted.connection.writer.write(theirs.span)
                    let got = try await read(mine.count, from: &box.accepted.connection.reader)
                    try await box.accepted.connection.writer.write([Byte(bitPattern: 9)].span)
                    _ = try await read(1, from: &box.accepted.connection.reader)
                    try await Task.sleep(for: .milliseconds(seed % 3))
                    try await box.accepted.connection.writer.write([Byte(bitPattern: 5)].span)
                    return got == mine
                }
                try await client.writer.write(([Byte(bitPattern: UInt8(seed & 255)), Byte(bitPattern: UInt8(seed >> 8))] + mine).span)
                #expect(try await read(theirs.count, from: &client.reader) == theirs)
                #expect(try await read(1, from: &client.reader) == [Byte(bitPattern: 9)])
                await #expect(throws: Clock.Interruption<Socket.Failure>.expired(.left(.cancelled))) {
                    try await ContinuousClock().within(.milliseconds(seed % 5)) { () async throws(Socket.Failure) in
                        _ = try await Stream.Laws.read(once: &client.reader, maximum: 1)
                    }
                }
                try await client.writer.write([Byte(bitPattern: 1)].span)
                #expect(try await read(1, from: &client.reader) == [Byte(bitPattern: 5)])
                #expect(try await peer.value)
                await client.close()
            }

            final class Box: @unchecked Sendable {
                var accepted: Socket.Accepted
                init(_ accepted: consuming Socket.Accepted) { self.accepted = accepted }
            }

            @Test(arguments: `Socket Tests`.Backend.allCases)
            func `many short connections, data in both directions and cancelled reads, lose no wakeup`(on backend: `Socket Tests`.Backend) async throws {
                let io = try await backend.own
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let address = try #require(try listener.address)
                try await withThrowingTaskGroup(of: Void.self) { group in
                    var next = 0
                    while next < Self.connections {
                        if next >= Self.width { try await group.next() }
                        let seed = next
                        group.addTask {
                            let client = try await Socket.connect(to: address, io: io)
                            let server = try await listener.accept()
                            try await Self.connection(seed, client: client, server: server)
                        }
                        next += 1
                    }
                    try await group.waitForAll()
                }
                await io.runner.shutdown()
            }
        }
    }
#endif
