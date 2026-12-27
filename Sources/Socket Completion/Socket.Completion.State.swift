#if Completion && os(Linux)
    import Kernel
    import Kernel_Completion
    import Socket
    import Thread_Completion
    import Thread_Lease

    extension Socket.Completion {
        struct State: ~Copyable {
            var accepting: Kernel.Completion.Actor.Series?
            var receiving: Kernel.Completion.Actor.Series?
            var rest: Rest?
            var isEnded = false
        }
    }
#endif
