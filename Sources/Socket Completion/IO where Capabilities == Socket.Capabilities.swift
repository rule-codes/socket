#if Completion && os(Linux)
    public import IO
    public import Kernel
    public import Kernel_Completion
    public import Memory
    public import Socket
    public import Thread_Completion

    extension IO where Capabilities == Socket.Capabilities {

        public static func completion(
            on actor: Kernel.Completion.Actor,
            threshold: Memory.Address.Count = 16_384
        ) -> IO<Socket.Capabilities> {
            IO(capabilities: .completion(actor, threshold: threshold), runner: Runner(actor: actor, shutdown: {}))
        }

        public static func completion(
            buffers count: Memory.Pool.Count = 64,
            size: Memory.Address.Count = 16_384,
            threshold: Memory.Address.Count = 16_384
        ) async throws(Socket.Failure) -> IO<Socket.Capabilities> {
            let actor: Kernel.Completion.Actor
            do throws(Kernel.Completion.Error) {
                actor = try Kernel.Completion.Actor()
                try await actor.provide(group: Kernel.Completion.Buffer.Group(1), count: count, size: size)
            } catch {
                throw Socket.Failure(error)
            }
            return IO(
                capabilities: .completion(actor, threshold: threshold),
                runner: Runner(actor: actor, shutdown: { await actor.shutdown() })
            )
        }
    }
#endif
