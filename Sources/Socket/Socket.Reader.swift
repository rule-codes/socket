#if !os(Windows)
    public import Byte
    public import Stream
    import Kernel_Event
    import Thread_Event
    import Thread_Event_Stream

    extension Socket {

        public struct Reader: ~Copyable, Sendable {
            let half: Half
            private var ended = false

            init(_ registration: Kernel.Event.Registration) {
                self.half = Half(registration: registration, how: .read)
            }
        }
    }

    extension Socket.Reader: Stream.Reader {

        public mutating func read(into output: inout OutputSpan<Byte>) async throws(Socket.Failure) -> Void? {
            if ended { return () }
            let end: Void? = try await half.registration.read(into: &output)
            ended = end != nil
            return end
        }

        public consuming func close() async {
            let last = half.registration
            _ = consume self
            await Kernel.Event.Registration.close(last)
        }
    }
#endif
