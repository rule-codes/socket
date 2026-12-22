#if os(Linux) && !DEBUG
    import Benchmark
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
    }
#endif
