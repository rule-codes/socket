#if Blocking && !os(Windows)
    public import IO
    public import Socket
    public import Thread

    extension IO where Capabilities == Socket.Capabilities {

        public static func blocking(timeout: Duration? = nil) -> IO<Socket.Capabilities> {
            blocking(on: Thread::Thread.Executor(mode: .serial), timeout: timeout)
        }

        public static func blocking(
            on executor: Thread::Thread.Executor,
            timeout: Duration? = nil
        ) -> IO<Socket.Capabilities> {
            let waiters = Socket.Blocking.Waiters()
            return IO(
                capabilities: .blocking(waiters, timeout: timeout),
                runner: Runner(actor: Thread::Thread.Actor(executor: executor), shutdown: { waiters.shutdown() })
            )
        }
    }
#endif
