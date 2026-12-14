extension Socket.Split {

    @unsafe
    // swift-linter:disable:next unchecked sendable without reason
    // REASON: both halves of one split read the handle through this pointer; the split owns the handle and frees it only after both halves ended.
    internal struct Shared: @unchecked Sendable {

        internal let pointer: UnsafePointer<Socket.Handle>
    }
}
