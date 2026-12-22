#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import IO
    import Socket
    import Socket_Blocking
    import Testing
    import Thread

    extension Allocations {

        @Test(.timeLimit(.minutes(1)))
        func `a blocking backend allocates what it holds: its waiters, its operations and its runner`() {
            let executor = Thread::Thread.Executor(mode: .serial)
            Self.record("IO.blocking(on:timeout:)", expected: 11) {
                Benchmark.consume(IO<Socket.Capabilities>.blocking(on: executor))
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a blocking backend of its own thread also allocates the executor`() {
            Self.record("IO.blocking(timeout:)", expected: 31) {
                Benchmark.consume(IO<Socket.Capabilities>.blocking())
            }
        }
    }
#endif
