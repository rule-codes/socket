#if Completion && os(Linux)
    import Byte
    import Cardinal
    import IO
    import Kernel
    import Kernel_Completion
    import Memory
    import Pair
    import Socket
    import Socket_Completion
    #if Event
        import Socket_Event
    #endif
    import Stream
    import Stream_Test_Support
    import Testing
    import Thread_Completion
    import Thread_Lease

    @Suite(.timeLimit(.minutes(1)), .enabled(if: Kernel.IO.Uring.isSupported, "the kernel refuses io_uring"))
    struct `Socket.Completion Tests` {

        static func io(
            buffers: Memory.Pool.Count,
            size: Memory.Address.Count = 4096
        ) async throws -> (io: IO<Socket.Capabilities>, actor: Kernel.Completion.Actor) {
            let actor = try Kernel.Completion.Actor()
            try await actor.provide(group: Kernel.Completion.Buffer.Group(1), count: buffers, size: size)
            return (.completion(on: actor), actor)
        }

        static func bytes(_ numbers: ClosedRange<UInt8>) -> [Byte] { numbers.map { Byte(bitPattern: $0) } }

        static func lease(_ reader: inout Socket.Reader) async throws -> [Byte]? {
            guard let lease = try await reader.lease() else { return nil }
            let span = lease.span
            return span.indices.map { span[$0] }
        }

        @Test
        func `a runner that cannot provide its buffers is refused with the kernel's error`() async {
            await #expect(throws: Socket.Failure.self) {
                _ = try await IO<Socket.Capabilities>.completion(buffers: 0)
            }
        }

        #if Event
            @Test
            func `many accepts, and many receives, cost one submission each`() async throws {
                let (io, actor) = try await Self.io(buffers: 8)
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let address = try #require(try listener.address)
                var client = try await Socket.connect(to: address, io: io)
                var accepted = try await listener.accept()
                let first = await actor.submissions
                for _ in 0..<5 {
                    let other = try await Socket.connect(to: address, io: .events(on: .shared()))
                    _ = try await listener.accept()
                    await other.close()
                }
                #expect(await actor.submissions == first)
                for round in 1...5 as ClosedRange<UInt8> {
                    try await client.writer.write(Self.bytes(1...round).span)
                    #expect(try await Self.lease(&accepted.connection.reader) == Self.bytes(1...round))
                }
                #expect(await actor.submissions.subtract.saturating(first) == .one)
                await client.writer.close()
                #expect(try await Self.lease(&accepted.connection.reader) == nil)
            }
        #endif

        @Test
        func `a read into little room keeps the rest of the buffer for the next read`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            var pair = try await Socket.pair(io: io)
            try await pair.first.writer.write(Self.bytes(1...5).span)
            #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 2).bytes == Self.bytes(1...2))
            #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 2).bytes == Self.bytes(3...4))
            #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 2).bytes == Self.bytes(5...5))
        }

        @Test
        func `connections dropped with unread bytes give every buffer back`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            for _ in 0..<20 {
                var pair = try await Socket.pair(io: io)
                try await pair.first.writer.write(Self.bytes(1...3).span)
                #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 1).bytes.count == 1)
                try await pair.first.writer.write(Self.bytes(4...6).span)
            }
            var pair = try await Socket.pair(io: io)
            while true {
                try await pair.first.writer.write(Self.bytes(7...9).span)
                do throws(Socket.Failure) {
                    guard let lease = try await pair.second.reader.lease() else { break }
                    #expect(lease.count >= 3)
                    break
                } catch .right(.platform(.ENOBUFS)) {
                    try await Task.sleep(for: .milliseconds(5))
                }
            }
        }

        @Test
        func `a read goes on in order while another connection holds every buffer`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            var held = try await Socket.pair(io: io)
            try await held.first.writer.write(Self.bytes(1...1).span)
            let one = try await held.second.reader.lease()
            try await held.first.writer.write(Self.bytes(2...2).span)
            let two = try await held.second.reader.lease()

            var pair = try await Socket.pair(io: io)
            for round in 1...20 as ClosedRange<UInt8> {
                try await pair.first.writer.write(Self.bytes(round...round).span)
                #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 8).bytes == Self.bytes(round...round))
            }
            one?.release()
            two?.release()
        }

        @Test(arguments: [4096, 65_536])
        func `a lease is sent whole, without a copy from 16384 bytes on`(size: Int) async throws {
            let (io, actor) = try await Self.io(buffers: 16, size: 16_384)
            await actor.pool(count: 1, size: Memory.Address.Count(UInt(size)))
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            var accepted = try await listener.accept()
            let message = (0..<size).map { Byte(bitPattern: UInt8(truncatingIfNeeded: $0 &* 13)) }

            var lease = try await actor.lease(minimum: Memory.Address.Count(UInt(size)))
            lease.fill { output in
                for byte in message { output.append(byte) }
            }
            try await client.writer.write(&lease)
            #expect(try await Self.read(&accepted.connection.reader, count: size) == message)
            #expect(await actor.notices == (size < 16_384 ? .zero : .one))
            _ = consume lease
            await actor.shutdown()
        }

        @Test
        func `a lease sent to a closed connection fails, and the process lives on`() async throws {
            let (io, actor) = try await Self.io(buffers: 16, size: 16_384)
            await actor.pool(count: 1, size: 16_384)
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            var client = try await Socket.connect(to: #require(try listener.address), io: io)
            let accepted = try await listener.accept()
            await accepted.connection.close()
            await listener.close()
            var failure: Socket.Failure?
            for _ in 0..<200 where failure == nil {
                var lease = try await actor.lease(minimum: 16_384)
                lease.fill { output in
                    for _ in 0..<16_384 { output.append(Byte(bitPattern: 1)) }
                }
                do throws(Socket.Failure) {
                    try await client.writer.write(&lease)
                } catch {
                    failure = error
                }
                _ = consume lease
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(failure == .right(.writeClosed) || failure == .right(.platform(.ECONNRESET)))
            await actor.shutdown()
        }

        static func read(_ reader: inout Socket.Reader, count: Int) async throws -> [Byte] {
            var bytes: [Byte] = []
            while bytes.count < count {
                let step = try await Stream.Laws.read(once: &reader, maximum: 5000).bytes
                guard !step.isEmpty else { break }
                bytes += step
            }
            return bytes
        }
    }
#endif
