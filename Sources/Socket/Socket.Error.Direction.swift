extension Socket.Error {

    public enum Direction: Sendable, Equatable {
        case read
        case write
    }
}
