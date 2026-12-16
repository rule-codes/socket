#if Blocking && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket

    extension Socket.Capabilities {

        static func blocking(_ waiters: Socket.Blocking.Waiters, timeout: Duration?) -> Socket.Capabilities {
            Socket.Capabilities(
                waiting: Socket.Blocking.self,
                open: { descriptor, _ throws(Socket.Failure) in
                    Socket.Handle(try Socket.Blocking(descriptor, waiters: waiters, timeout: timeout))
                },
                close: { handle in _ = consume handle }
            )
        }
    }
#endif
