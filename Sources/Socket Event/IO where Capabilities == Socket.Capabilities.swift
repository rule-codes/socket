#if Event && !os(Windows)
    public import IO
    public import Kernel_Event
    public import Socket
    public import Thread_Event

    extension IO where Capabilities == Socket.Capabilities {

        public static func events(on actor: Kernel.Event.Actor) -> IO<Socket.Capabilities> {
            IO(capabilities: .events(actor), runner: Runner(actor: actor, shutdown: {}))
        }

        public static func platform() throws(Socket.Failure) -> IO<Socket.Capabilities> {
            .events(on: try .shared())
        }

        public static func events() throws(Socket.Failure) -> IO<Socket.Capabilities> {
            let actor = try Kernel.Event.Actor()
            return IO(capabilities: .events(actor), runner: Runner(actor: actor, shutdown: { await actor.shutdown() }))
        }
    }
#endif
