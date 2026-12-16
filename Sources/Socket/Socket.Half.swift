#if !os(Windows)
    import Kernel
    import Kernel_Event
    import Thread_Event

    extension Socket {

        struct Half: ~Copyable, Sendable {
            let registration: Kernel.Event.Registration
            let how: Kernel.Socket.Shutdown.How

            deinit {
                do throws(Kernel.Socket.Shutdown.Error) {
                    try Kernel.Socket.Shutdown.shutdown(registration.descriptor, how: how)
                } catch {
                }
            }
        }
    }
#endif
