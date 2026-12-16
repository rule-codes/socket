#if !os(Windows)
    extension Socket {

        public struct Datagram: Sendable {

            public let peer: Address?

            public let isTruncated: Bool
        }
    }
#endif
