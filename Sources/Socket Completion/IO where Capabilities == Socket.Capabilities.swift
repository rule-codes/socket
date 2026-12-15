#if Completion
    public import IO
    public import Kernel
    public import Socket
    internal import Socket_Event
    internal import Thread_Event

    #if os(Linux)
        public import Thread_Completion
    #endif

    #if os(Linux)
        extension IO where Capabilities == Socket.Capabilities {

            public static func completion(
                on actor: POSIX.Kernel.Completion.Actor,
                group: POSIX.Kernel.Completion.Buffer.Group,
                threshold: Memory.Address.Count = 16_384
            ) -> IO<Socket.Capabilities> {
                IO(capabilities: .completion(actor, group: group, threshold: threshold), runner: Self.Runner(actor: actor, shutdown: {}))
            }

            public static func completion(
                buffers count: Memory.Pool.Count = 64,
                size: Memory.Address.Count = 16_384,
                threshold: Memory.Address.Count = 16_384
            ) async throws(Socket.Error) -> IO<Socket.Capabilities> {
                let actor: POSIX.Kernel.Completion.Actor
                let group = POSIX.Kernel.Completion.Buffer.Group(1)
                do throws(POSIX.Kernel.Completion.Error) {
                    actor = try POSIX.Kernel.Completion.Actor()
                    try await actor.provide(group: group, count: count, size: size)
                } catch {
                    throw Socket.Error(error)
                }
                let stop = Socket.Capabilities.Stop()
                return IO(
                    capabilities: .completion(actor, group: group, threshold: threshold, stop: stop),
                    runner: Self.Runner(
                        actor: actor,
                        shutdown: {
                            stop.stopped.store(true, ordering: .releasing)
                            await actor.shutdown()
                        }
                    )
                )
            }
        }
    #endif

    extension IO where Capabilities == Socket.Capabilities {

        public static func platform() async throws(Socket.Error) -> IO<Socket.Capabilities> {
            #if os(Linux)
                do throws(Socket.Error) {
                    return try await completion()
                } catch {}
            #endif
            do throws(POSIX.Kernel.Event.Failure) {
                return try events()
            } catch {
                throw Socket.Error(error)
            }
        }
    }
#endif
