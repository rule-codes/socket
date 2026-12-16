#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import Kernel
    import Kernel_Event
    import Socket
    import Testing

    extension Allocations {

        @Test(.timeLimit(.minutes(1)))
        func `a read of bytes that are there, and a write into free buffer space, allocate nothing`() async throws {
            let events = try Kernel.Event.Actor.shared()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), events: events)
            let address = try #require(try listener.address)
            var client = try await Socket.connect(to: address, on: events)
            let accepted = try await listener.accept()
            var server = accepted.connection
            let bytes = [Byte](repeating: Byte(7), count: 256)
            try await client.writer.write(bytes.span)
            let one = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 1)
            defer { unsafe one.deallocate() }
            await Self.record("Socket.Reader.read(into:)", expected: 0) {
                var output = unsafe OutputSpan(buffer: one, initializedCount: 0)
                do throws(Socket.Failure) { Benchmark.consume(try await server.reader.read(into: &output)) } catch {}
            }
            await Self.record("Socket.Writer.write(_:)", expected: 0) {
                do throws(Socket.Failure) { try await client.writer.write(bytes.span) } catch {}
            }
        }
    }
#endif
