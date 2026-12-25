#if Completion && os(Windows)
    public import IO
    public import Kernel
    import Kernel_Completion
    public import Socket
    public import Thread_Completion

    extension IO where Capabilities == Socket.Capabilities {

        public static func completion(on actor: Kernel.Completion.Actor) -> IO<Socket.Capabilities> {
            IO(capabilities: .completion(actor), runner: Runner(actor: actor, shutdown: {}))
        }

        public static func completion(room capacity: Cardinal = 4096) async throws(Socket.Failure) -> IO<Socket.Capabilities> {
            let actor: Kernel.Completion.Actor
            do throws(Kernel.Completion.Error) {
                actor = Kernel.Completion.Actor(kernel: try Kernel.Completion.port(capacity: capacity))
            } catch {
                throw Socket.Failure(error)
            }
            return IO(
                capabilities: .completion(actor),
                runner: Runner(actor: actor, shutdown: { await actor.shutdown() })
            )
        }
    }
#endif
