#if Completion && os(Windows)
    import Byte
    import Kernel
    import Memory

    extension Socket.Completion {

        // SAFETY: the bytes are written in the initializer alone; after it the system reads them until the operation that holds the room ends.
        @safe
        final class Room: @unchecked Sendable {
            private let bytes: UnsafeMutableBufferPointer<Byte>

            init(count: Int) {
                unsafe self.bytes = .allocate(capacity: count)
                unsafe self.bytes.initialize(repeating: Byte(0))
            }

            init(_ span: Span<Byte>) {
                precondition(!span.isEmpty, "a send that waits has bytes")
                unsafe self.bytes = .allocate(capacity: span.count)
                for index in span.indices { unsafe bytes.initializeElement(at: index, to: span[index]) }
            }

            deinit {
                unsafe bytes.deallocate()
            }
        }
    }

    extension Socket.Completion.Room {

        var count: Memory.Address.Count { unsafe Memory.Address.Count(UInt(bytes.count)) }

        var address: Memory.Address {
            guard let base = unsafe bytes.baseAddress else { preconditionFailure("a room has at least one byte") }
            return unsafe Memory.Address(base)
        }
    }
#endif
