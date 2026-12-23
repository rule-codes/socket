#if !os(Windows)
    public import Byte
    import Cardinal
    import IO
    public import Kernel
    import Kernel_Event
    public import Stream
    import Thread_Event
    public import Thread_Lease

    extension Socket {

        public struct Reader: ~Copyable, Sendable {
            let half: Half
            private var ended = false

            init(_ handle: Handle, io: IO<Capabilities>) {
                self.half = Half(handle: handle, io: io, how: .read)
            }
        }
    }

    extension Socket.Reader {

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try half.address }
        }

        public var peer: Socket.Address? {
            get throws(Socket.Failure) { try half.peer }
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

    extension Socket.Reader {

        public mutating func lease() async throws(Socket.Failure) -> sending Kernel.Lease? {
            guard let lease = half.io.capabilities.lease else { throw .right(.platform(.ENOTSUP)) }
            if ended { return nil }
            let lent = try await lease(half.handle)
            ended = lent == nil
            return lent
        }
    }
#endif
