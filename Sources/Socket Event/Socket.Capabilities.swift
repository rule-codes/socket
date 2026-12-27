#if Event && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Thread_Event

    extension Socket.Capabilities {

        static func events(_ actor: Kernel.Event.Actor) -> Socket.Capabilities {
            Socket.Capabilities(
                waiting: Kernel.Event.Registration.self,
                open: { descriptor, interest throws(Socket.Failure) in
                    Socket.Handle(try await actor.register(descriptor, for: interest))
                },
                close: { handle in
                    do throws(Socket.Failure) {
                        let registration = try handle.resource(as: Kernel.Event.Registration.self)
                        _ = consume handle
                        await Kernel.Event.Registration.close(registration)
                    } catch {}
                }
            )
        }
    }
#endif
