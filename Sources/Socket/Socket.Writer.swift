#if !os(Windows)
    public import Byte
    import Cardinal
    import IO
    public import Kernel
    public import Stream
    public import Thread_Lease

    extension Socket {

        public struct Writer: ~Copyable, Sendable {
            let half: Half

            init(_ handle: Handle, io: IO<Capabilities>) {
                self.half = Half(handle: handle, io: io, how: .write)
            }
        }
    }

    extension Socket.Writer {

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try half.address }
        }

        public var peer: Socket.Address? {
            get throws(Socket.Failure) { try half.peer }
        }
    }

    extension Socket.Writer: Stream.Writer {

        public mutating func write(_ bytes: Span<Byte>) async throws(Socket.Failure) {
            var rest = bytes
            while !rest.isEmpty {
                let count = try await half.io.capabilities.write(half.handle, rest)
                rest = rest.extracting(droppingFirst: Int(clamping: count))
            }
        }

        public consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Socket.Failure) {
            try await write(bytes)
            await close()
        }

        public consuming func close() async {
            await half.close()
        }
    }

    extension Socket.Writer {

        public mutating func write(_ lease: inout Kernel.Lease) async throws(Socket.Failure) {
            guard let lend = half.io.capabilities.lend, lease.count > 0 else { return try await write(lease.span) }
            let count = try await lend(half.handle, &lease)
            try await write(lease.span.extracting(droppingFirst: Int(clamping: count)))
        }
    }
#endif
