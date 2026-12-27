#if Completion && os(Windows)
    import Byte
    import Kernel
    import Memory

    extension Socket.Completion {

        // SAFETY: the bytes are written in the initializer alone; after it the system reads them until the operation that holds the room ends.
        @safe
        final class Room: @unchecked Sendable {
            private let bytes: UnsafeMutablePointer<Byte>
            let count: Memory.Address.Count

            init() {
                unsafe self.bytes = .allocate(capacity: 1)
                unsafe self.bytes.initialize(to: Byte(0))
                self.count = 1
            }

            init(_ span: Span<Byte>) {
                unsafe self.bytes = .allocate(capacity: span.count)
                for index in span.indices { unsafe (bytes + index).initialize(to: span[index]) }
                self.count = Memory.Address.Count(span.count.magnitude)
            }

            deinit {
                unsafe bytes.deallocate()
            }
        }
    }

    extension Socket.Completion.Room {

        var address: Memory.Address { unsafe Memory.Address(bytes) }
    }
#endif
