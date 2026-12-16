#if !os(Windows)
    import Kernel
    import Kernel_Event
    import Thread_Event

    extension Kernel.Event.Error {

        init(_ error: Kernel.Socket.Error) {
            self = .platform(error.code)
        }
    }
#endif
