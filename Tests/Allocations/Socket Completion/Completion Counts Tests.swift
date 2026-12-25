#if os(Linux) && !DEBUG
    import Benchmark
    import Byte
    import IO
    import Socket
    import Socket_Completion
    import Testing

    extension Allocations {

        @Test(.timeLimit(.minutes(1)))
        func `a completion backend allocates its actor, its ring's buffers, its operations and its runner`() async {
            await Self.record("IO.completion(buffers:size:threshold:)", expected: 38) {
                do throws(Socket.Failure) { Benchmark.consume(try await IO<Socket.Capabilities>.completion()) } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a hundred receives into leases of the kernel's buffers allocate once in all, not once each`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            var pair = try await Socket.pair(io: io)
            let byte = [Byte](repeating: Byte(7), count: 1)
            try await pair.first.writer.write(byte.span)
            _ = try await pair.second.reader.lease()
            await Self.record("Socket.Reader.lease()", expected: 1) {
                do throws(Socket.Failure) {
                    for _ in 0..<100 {
                        try await pair.first.writer.write(byte.span)
                        if let lease = try await pair.second.reader.lease() { Benchmark.consume(lease.count) }
                    }
                } catch {}
            }
        }
    }
#endif
