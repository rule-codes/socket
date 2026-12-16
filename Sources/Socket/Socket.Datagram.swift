#if !os(Windows)
    extension Socket {

        public struct Datagram: Sendable {

            public let peer: Address?

            public let isTruncated: Bool

            public init(peer: Address?, isTruncated: Bool) {
                self.peer = peer
                self.isTruncated = isTruncated
            }
        }
    }
#endif
