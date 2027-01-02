extension Socket {

    @frozen
    public struct Accepted: ~Copyable {

        public var connection: Connection

        public let peer: Address?

        init(connection: consuming Connection, peer: Address?) {
            self.connection = connection
            self.peer = peer
        }
    }
}
