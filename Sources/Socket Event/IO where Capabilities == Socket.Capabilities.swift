#if Event
    public import IO
    public import Kernel
    public import Socket
    public import Thread_Event

    extension IO where Capabilities == Socket.Capabilities {

        public static func events(
            on actor: POSIX.Kernel.Event.Actor
        ) -> IO<Socket.Capabilities> {
            IO(capabilities: .events(actor), runner: Self.Runner(actor: actor, shutdown: {}))
        }

        public static func events() throws(POSIX.Kernel.Event.Failure) -> IO<Socket.Capabilities> {
            let actor = try POSIX.Kernel.Event.Actor()
            return IO(
                capabilities: .events(actor),
                runner: Self.Runner(actor: actor, shutdown: { await actor.shutdown() })
            )
        }
    }
#endif
