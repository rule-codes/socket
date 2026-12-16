#if Blocking && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Synchronization

    extension Socket.Blocking.Waiters {

        struct State {
            var idle: [Socket.Blocking.Waiter] = []
            var busy: [ObjectIdentifier: Socket.Blocking.Waiter] = [:]
            var open = true
        }
    }
#endif
