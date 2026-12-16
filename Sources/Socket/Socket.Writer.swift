#if !os(Windows)
    public import Byte
    public import Stream
    import Kernel_Event
    import Thread_Event
    import Thread_Event_Stream

    extension Socket {

        public struct Writer: ~Copyable, Sendable {
            let half: Half

            init(_ registration: Kernel.Event.Registration) {
                self.half = Half(registration: registration, how: .write)
            }
        }
    }

    extension Socket.Writer: Stream.Writer {

        public mutating func write(_ bytes: Span<Byte>) async throws(Socket.Failure) {
            try await half.registration.write(bytes)
        }

        public consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Socket.Failure) {
            try await half.registration.write(bytes)
            await close()
        }

        public consuming func close() async {
            let last = half.registration
            _ = consume self
            await Kernel.Event.Registration.close(last)
        }
    }
#endif
