#if Completion && os(Linux)
    internal import Socket
    internal import Synchronization

    extension Socket.Capabilities {

        internal final class Stop: Sendable {

            let stopped = Atomic<Bool>(false)

            init() {}
        }
    }

    extension Socket.Capabilities.Stop {

        func check() throws(Socket.Error) {
            if stopped.load(ordering: .acquiring) { throw .ioShutdown }
        }
    }
#endif
