#if Event
    internal import Kernel
    internal import Socket
    internal import Synchronization
    internal import Thread_Event

    extension Socket.Event {

        internal final class Owner: Sendable {
            internal let actor: POSIX.Kernel.Event.Actor
            private let running: Mutex<Bool>

            internal init(_ actor: POSIX.Kernel.Event.Actor) {
                self.actor = actor
                self.running = Mutex(true)
            }
        }
    }

    extension Socket.Event.Owner {

        internal func snapshot() throws(Socket.Error) -> POSIX.Kernel.Event.Actor {
            try running.withLock { running throws(Socket.Error) in
                guard running else { throw .ioShutdown }
                return actor
            }
        }

        internal func optional() -> POSIX.Kernel.Event.Actor? {
            running.withLock { $0 ? actor : nil }
        }

        internal func stop() {
            running.withLock { running in
                running = false
            }
        }

        internal func shutdown() async {
            stop()
            await actor.shutdown()
        }
    }
#endif
