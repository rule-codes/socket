#if !os(Windows)
    extension Socket {

        @frozen
        public struct Accepted: ~Copyable, Sendable {

            public var connection: Connection

            public let peer: Address?

            init(connection: consuming Connection, peer: Address?) {
                self.connection = connection
                self.peer = peer
            }
        }
    }
#endif
