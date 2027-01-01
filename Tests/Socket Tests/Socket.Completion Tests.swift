#if Completion && os(Linux)
    import Byte
    import Cardinal
    import IO
    import Kernel
    import Kernel_Completion
    import Kernel_Event
    import Memory
    import Ownership
    import Pair
    import Socket
    @testable import Socket_Completion
    #if Event
        import Socket_Event
    #endif
    import Stream
    import Stream_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Thread_Completion
    import Thread_Lease

    @Suite(.hang, .enabled(if: Kernel.IO.Uring.isSupported, "the kernel refuses io_uring"))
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
        func `the end of the read half drops the rest that waits for the next read`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            let own = io.capabilities
            let ends = try ISO.`9945`.Kernel.Socket.Pair.create()
            let (peer, handle) = (try await own.open(ends.first, .write), try await own.open(ends.second, .read))
            #expect(try await own.write(peer, Self.bytes(1...5).span) == 5)
            #expect(try await Self.read(handle, room: 2, by: own) == Self.bytes(1...2))
            own.end(handle, .read)
            #expect(try await Self.read(handle, room: 8, by: own).isEmpty)
            await own.close(handle)
            await own.close(peer)
        }

        @Test
        func `reads and the end of their half on many threads at once are safe`() async throws {
            let (io, _) = try await Self.io(buffers: 64)
            let own = io.capabilities
            for _ in 0..<100 {
                let ends = try ISO.`9945`.Kernel.Socket.Pair.create()
                let (peer, handle) = (try await own.open(ends.first, .write), try await own.open(ends.second, .read))
                #expect(try await own.write(peer, Self.bytes(1...64).span) == 64)
                #expect(try await Self.read(handle, room: 1, by: own) == Self.bytes(1...1))
                async let ended: Void = Self.end(handle, by: own)
                var last = UInt8(1)
                while let byte = try await Self.read(handle, room: 1, by: own).first {
                    #expect(byte.underlying == last + 1)
                    last = byte.underlying
                }
                await ended
                await own.close(handle)
                await own.close(peer)
            }
        }

        @concurrent
        static func end(_ handle: Socket.Handle, by own: Socket.Capabilities) async {
            own.end(handle, .read)
        }

        static func read(_ handle: Socket.Handle, room: Int, by own: Socket.Capabilities) async throws -> [Byte] {
            let buffer = UnsafeMutableBufferPointer<Byte>.allocate(capacity: room)
            defer { unsafe buffer.deallocate() }
            var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
            _ = try await own.read(handle, &output)
            return output.span.indices.map { output.span[$0] }
        }

        @Test
        func `many reads into room of one's own cost one submission`() async throws {
            let (io, actor) = try await Self.io(buffers: 8)
            var pair = try await Socket.pair(io: io)
            let first = await actor.submissions
            for round in 1...5 as ClosedRange<UInt8> {
                try await pair.first.writer.write(Self.bytes(1...round).span)
                #expect(try await Stream.Laws.read(once: &pair.second.reader, maximum: 8).bytes == Self.bytes(1...round))
            }
            #expect(await actor.submissions.subtract.saturating(first) == .one)
        }

        @Test
        func `the end of the read half ends a read that waits`() async throws {
            let (io, actor) = try await Self.io(buffers: 2)
            let own = io.capabilities
            let ends = try ISO.`9945`.Kernel.Socket.Pair.create()
            let (peer, handle) = (try await own.open(ends.first, .write), try await own.open(ends.second, .read))
            let first = await actor.submissions
            async let bytes = Self.read(handle, room: 8, by: own)
            while await actor.submissions == first {}
            own.end(handle, .read)
            #expect(try await bytes.isEmpty)
            await own.close(handle)
            await own.close(peer)
        }

        @Test
        func `a reader that closes gives its buffers back while its writer lives`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            for _ in 0..<20 {
                var pair = try await Socket.pair(io: io)
                try await pair.first.writer.write(Self.bytes(1...3).span)
                #expect(try await Self.lease(&pair.second.reader) == Self.bytes(1...3))
                try await pair.first.writer.write(Self.bytes(4...6).span)
                await pair.second.reader.close()
                var next = try await Socket.pair(io: io)
                try await next.first.writer.write(Self.bytes(7...9).span)
                while true {
                    do throws(Socket.Failure) {
                        guard let lease = try await next.second.reader.lease() else { break }
                        #expect(lease.count == 3)
                        break
                    } catch .right(.platform(.ENOBUFS)) {
                        continue
                    }
                }
                await pair.second.writer.close()
            }
        }

        @Test
        func `a handle that closes without the end of its read half gives its buffers back`() async throws {
            let (io, _) = try await Self.io(buffers: 2)
            let own = io.capabilities
            for _ in 0..<20 {
                let ends = try ISO.`9945`.Kernel.Socket.Pair.create()
                let (peer, handle) = (try await own.open(ends.first, .write), try await own.open(ends.second, .read))
                #expect(try await own.write(peer, Self.bytes(1...3).span) == 3)
                while true {
                    do throws(Socket.Failure) {
                        guard let lease = try await own.lease?(handle) else { break }
                        #expect(lease.count == 3)
                        break
                    } catch .right(.platform(.ENOBUFS)) {
                        continue
                    }
                }
                #expect(try await own.write(peer, Self.bytes(4...6).span) == 3)
                await own.close(handle)
                await own.close(peer)
            }
        }

        @Test
        func `the cancelled accept of one task leaves the accept of another waiting`() async throws {
            let (io, actor) = try await Self.io(buffers: 2)
            let own = io.capabilities
            let descriptor = try Socket.open(.inet, .stream)
            try Kernel.Socket.Listen.listen(descriptor, backlog: .max)
            let listener = try await own.open(descriptor, .read)
            let address = try #require(try own.address(listener))
            for _ in 0..<50 {
                let given = Task { try await own.accept(listener).length }
                let kept = Task { try await own.accept(listener).length }
                for _ in 0..<20 { _ = await actor.submissions }
                given.cancel()
                await #expect(throws: Socket.Failure.left(.cancelled)) { _ = try await given.value }
                let client = try await Socket.connect(to: address, io: io)
                #expect(try await kept.value > 0)
                await client.close()
            }
            await own.close(listener)
        }

        @Test
        func `after the end there is no lease, and an empty lease is written like any bytes`() async throws {
            let (io, actor) = try await Self.io(buffers: 2)
            var pair = try await Socket.pair(io: io)
            await actor.pool(count: 1, size: 4096)
            var lease = try await actor.lease(minimum: 1)
            try await pair.first.writer.write(&lease)
            _ = consume lease
            await pair.first.writer.close()
            #expect(try await Self.lease(&pair.second.reader) == nil)
            #expect(try await Self.lease(&pair.second.reader) == nil)
            await actor.shutdown()
        }

        @Test
        func `a lease sent on what is no socket, or on a runner that shut down, fails with the reason`() async throws {
            let (io, actor) = try await Self.io(buffers: 2)
            let own = io.capabilities
            let lend = try #require(own.lend)
            await actor.pool(count: 1, size: 65_536)
            let pipe = try ISO.`9945`.Kernel.Pipe.pipe()
            let handle = try await own.open(ISO.`9945`.Kernel.Descriptor.Duplicate.duplicate(pipe.write), .write)
            var lease = try await actor.lease(minimum: 65_536)
            lease.fill { output in
                for _ in 0..<65_536 { output.append(Byte(bitPattern: 1)) }
            }
            await #expect(throws: Socket.Failure.right(.platform(.ENOTSOCK))) { _ = try await lend(handle, &lease) }
            await actor.shutdown()
            await #expect(throws: Socket.Failure.left(.shutdown)) { _ = try await lend(handle, &lease) }
            _ = consume lease
            await own.close(handle)
        }

        #if Event
            @Test
            func `what a back end left of a lease is written after it`() async throws {
                let live = try IO<Socket.Capabilities>.platform().capabilities
                let io = try Socket.Capabilities.events(lend: { handle, lease throws(Socket.Failure) in
                    try await live.write(handle, lease.span.extracting(first: 1))
                })
                let actor = try Kernel.Completion.Actor()
                await actor.pool(count: 1, size: 4096)
                var lease = try await actor.lease(minimum: 5)
                lease.fill { output in
                    for byte in Self.bytes(1...5) { output.append(byte) }
                }
                var pair = try await Socket.pair(io: io)
                try await pair.first.writer.write(&lease)
                _ = consume lease
                #expect(try await Self.read(&pair.second.reader, count: 5) == Self.bytes(1...5))
                await actor.shutdown()
            }
        #endif

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"))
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

        @Test(arguments: [4096, 16_384, 65_536])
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

        @Test(arguments: [false, true])
        func `leases sent to a full connection wait until the peer reads, and arrive whole`(overTCP: Bool) async throws {
            let (io, actor) = try await Self.io(buffers: 16, size: 16_384)
            await actor.pool(count: 1, size: 1_048_576)
            var pair = overTCP ? try await Self.tcp(io: io) : try await Socket.pair(io: io)
            let message = (0..<1_048_576).map { Byte(bitPattern: UInt8(truncatingIfNeeded: $0 &* 13)) }
            let peer = Ownership.Slot(pair.second)
            async let got = Self.drain(peer, count: 4 * message.count)
            for _ in 0..<4 {
                var lease = try await actor.lease(minimum: 1_048_576)
                lease.fill { output in
                    for byte in message { output.append(byte) }
                }
                try await pair.first.writer.write(&lease)
                _ = consume lease
            }
            #expect(try await got == message + message + message + message)
            await actor.shutdown()
        }

        static func tcp(io: IO<Socket.Capabilities>) async throws -> Pair<Socket.Connection, Socket.Connection> {
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let first = try await Socket.connect(to: #require(try listener.address), io: io)
            let second = try await listener.accept()
            await listener.close()
            return Pair(first, second.connection)
        }

        static func drain(_ peer: Ownership.Slot<Socket.Connection>, count: Int) async throws -> [Byte] {
            guard var peer = peer.take() else { return [] }
            return try await read(&peer.reader, count: count)
        }

        @Test
        func `a failure of the runner keeps its meaning as a failure of a socket`() {
            let failures: [(Kernel.Completion.Failure, Socket.Failure)] = [
                (.cancelled, .left(.cancelled)),
                (.shutdown, .left(.shutdown)),
                (.invalidDescriptor, .right(.invalidDescriptor)),
                (.tooManyOpen, .right(.platform(.EMFILE))),
                (.platform(.EIO), .right(.platform(.EIO))),
                (.kernel(.platform(.EIO)), .right(.platform(.EIO))),
                (.kernel(.invalidDescriptor), .right(.invalidDescriptor)),
                (.kernel(.unsupportedPlatform), .right(.platform(.ENOTSUP))),
                (.kernel(.submissionQueueFull), .right(.platform(.EAGAIN))),
                (.kernel(.exhausted), .right(.platform(.ENOBUFS))),
                (.kernel(.invalidSlot), .right(.platform(.EINVAL))),
            ]
            for (failure, expected) in failures { #expect(Socket.Failure(failure) == expected) }
        }

        @Test(.bug("https://github.com/rule-codes/Issues/issues/427"))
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
