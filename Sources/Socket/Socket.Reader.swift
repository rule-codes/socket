#if !os(Windows)
    public import Byte
    import Cardinal
    import IO
    public import Stream

    extension Socket {

        public struct Reader: ~Copyable, Sendable {
            let half: Half
            private var ended = false

            init(_ handle: Handle, io: IO<Capabilities>) {
                self.half = Half(handle: handle, io: io, how: .read)
            }
        }
    }

    extension Socket.Reader: Stream.Reader {

        public mutating func read(into output: inout OutputSpan<Byte>) async throws(Socket.Failure) -> Void? {
            precondition(!output.isFull, "a read needs free capacity")
            if ended { return () }
            ended = try await half.io.capabilities.read(half.handle, &output) == .zero
            return ended ? () : nil
        }

        public consuming func close() async {
            await half.close()
        }
    }
#endif
