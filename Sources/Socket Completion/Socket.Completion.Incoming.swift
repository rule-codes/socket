#if Completion && os(Windows)
    import Kernel
    import Synchronization

    extension Socket.Completion {

        final class Incoming: Sendable {
            // SAFETY: any task accepts and opens; the lock is held for one change of the set.
            private let attached = Mutex<Set<Handle>>([])

            init() {}
        }
    }

    extension Socket.Completion.Incoming {

        typealias Handle = Microsoft.Windows32.Kernel.Socket.Overlapped.Handle

        func insert(_ descriptor: borrowing Kernel.Socket.Descriptor) {
            let handle = Handle(descriptor)
            attached.withLock { _ = $0.insert(handle) }
        }

        func remove(_ descriptor: borrowing Kernel.Socket.Descriptor) -> Bool {
            let handle = Handle(descriptor)
            return attached.withLock { $0.remove(handle) != nil }
        }
    }
#endif
