extension Socket.TCP.Listener {

    public struct Connections: Sendable {

        public let listener: Socket.TCP.Listener

        internal init(listener: Socket.TCP.Listener) {
            self.listener = listener
        }
    }
}

extension Socket.TCP.Listener.Connections {

    public func next() async throws(Socket.Error) -> Socket.TCP.Connection? {
        do throws(Socket.Error) {
            return try await listener.accept()
        } catch .cancelled {
            return nil
        }
    }
}
