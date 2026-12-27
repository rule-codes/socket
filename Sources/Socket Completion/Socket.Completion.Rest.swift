#if Completion && os(Linux)
    import Byte
    import Cardinal
    import Kernel
    import Socket
    import Thread_Lease

    extension Socket.Completion {
        struct Rest: ~Copyable {
            private let lease: Kernel.Lease
            private var taken: UInt = 0

            init(_ lease: consuming Kernel.Lease) {
                self.lease = lease
            }
        }
    }

    extension Socket.Completion.Rest {
        var isEmpty: Bool { taken == lease.count.magnitude }

        mutating func move(into output: inout OutputSpan<Byte>) -> Cardinal {
            let bytes = lease.span.extracting(droppingFirst: Int(clamping: taken)).extracting(first: output.freeCapacity)
            for index in bytes.indices { output.append(bytes[index]) }
            taken += bytes.count.magnitude
            return Cardinal(bytes.count.magnitude)
        }
    }
#endif
