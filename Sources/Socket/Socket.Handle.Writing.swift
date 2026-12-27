internal import Synchronization

extension Socket.Handle {

    final class Writing: Sendable {
        private let ended = Atomic<Bool>(false)
        private let reset = Atomic<Bool>(false)
    }
}

extension Socket.Handle.Writing {

    var hasEnded: Bool { ended.load(ordering: .acquiring) }

    var isReset: Bool { reset.load(ordering: .acquiring) }

    func end() {
        ended.store(true, ordering: .releasing)
    }

    func abort() {
        reset.store(true, ordering: .releasing)
    }
}
