#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import IO
    import Socket
    import Socket_Event
    import Testing

    extension Allocations {

        @Test
        func `the platform backend allocates its operations and its runner over the shared actor`() {
            Self.record("IO.platform()", expected: 8) {
                do throws(Socket.Failure) { Benchmark.consume(try IO<Socket.Capabilities>.platform()) } catch {}
            }
        }

        @Test
        func `an event backend of its own also allocates the actor`() {
            Self.record("IO.events()", expected: 37) {
                do throws(Socket.Failure) { Benchmark.consume(try IO<Socket.Capabilities>.events()) } catch {}
            }
        }
    }
#endif
