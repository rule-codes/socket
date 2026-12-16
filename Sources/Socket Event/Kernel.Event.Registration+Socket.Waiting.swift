#if Event && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Thread_Event

    extension Kernel.Event.Registration: Socket.Waiting {}
#endif
