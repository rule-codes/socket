extension Socket.Split {

    internal enum Outcome<Read: Sendable, Write: Sendable, Failure: Swift.Error>: Sendable {
        case read(Result<Read, Failure>)
        case write(Result<Write, Failure>)
    }
}
