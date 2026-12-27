#if Event && !os(Windows)
    import Byte
    import Cardinal
    import IO
    import Kernel
    import Socket
    import Socket_Event
    import Synchronization
    import Thread_Lease

    extension Socket.Capabilities {

        static func events(
            open: (@Sendable (consuming Kernel.Socket.Descriptor, Socket.Interest) async throws(Socket.Failure) -> Socket.Handle)? = nil,
            connect: (@Sendable (Socket.Handle, Socket.Address) async throws(Socket.Failure) -> Void)? = nil,
            accept: (@Sendable (Socket.Handle) async throws(Socket.Failure) -> Socket.Accept.Result)? = nil,
            close: (@Sendable (consuming Socket.Handle) async -> Void)? = nil,
            lease: (@Sendable (Socket.Handle) async throws(Socket.Failure) -> sending Kernel.Lease?)? = nil,
            lend: (@Sendable (Socket.Handle, inout Kernel.Lease) async throws(Socket.Failure) -> Cardinal)? = nil
        ) throws(Socket.Failure) -> IO<Socket.Capabilities> {
            let events = try IO<Socket.Capabilities>.platform()
            let live = events.capabilities
            return IO(
                capabilities: Socket.Capabilities(
                    open: open ?? live.open,
                    connect: connect ?? live.connect,
                    accept: accept ?? live.accept,
                    read: live.read,
                    write: live.write,
                    receive: live.receive,
                    send: live.send,
                    address: live.address,
                    peer: live.peer,
                    end: live.end,
                    reset: live.reset,
                    close: close ?? live.close,
                    lease: lease,
                    lend: lend
                ),
                runner: events.runner
            )
        }

        final class Log: Sendable {
            // SAFETY: a lock, since the back end's calls come from any thread; it is held for one entry.
            private let lines = Mutex<[Swift.String]>([])

            var entries: [Swift.String] { lines.withLock { $0 } }

            func callAsFunction(_ line: Swift.String) { lines.withLock { $0.append(line) } }
        }
    }
#endif
