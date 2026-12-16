#if Blocking && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Synchronization

    extension Socket.Blocking {

        final class Waiters: Sendable {
            // swift-linter:disable:next lock without reason
            // REASON: any task takes and gives back a waiter, at the start and the end of a wait; no wait runs while the lock is held.
            private let state = Mutex(State())

            init() {}
        }
    }

    extension Socket.Blocking.Waiters {

        var isOpen: Bool { state.withLock { $0.open } }

        func wait(
            for interest: Kernel.Event.Interest,
            on resource: Socket.Blocking,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Failure) {
            let waiter = try take()
            defer { give(waiter) }
            try await waiter.wait(for: interest, on: resource, until: deadline, while: self)
        }

        func shutdown() {
            let busy = state.withLock { state in
                state.open = false
                state.idle = []
                return Array(state.busy.values)
            }
            for waiter in busy { waiter.wakeup.wake() }
        }

        private func take() throws(Socket.Failure) -> Socket.Blocking.Waiter {
            let idle = state.withLock { state in
                guard state.open, let waiter = state.idle.popLast() else { return nil as Socket.Blocking.Waiter? }
                state.busy[ObjectIdentifier(waiter)] = waiter
                return waiter
            }
            if let idle { return idle }
            let waiter = try Socket.Blocking.Waiter()
            let open = state.withLock { state in
                if state.open { state.busy[ObjectIdentifier(waiter)] = waiter }
                return state.open
            }
            guard open else { throw .left(.shutdown) }
            return waiter
        }

        private func give(_ waiter: Socket.Blocking.Waiter) {
            state.withLock { state in
                state.busy[ObjectIdentifier(waiter)] = nil
                if state.open { state.idle.append(waiter) }
            }
        }
    }
#endif
