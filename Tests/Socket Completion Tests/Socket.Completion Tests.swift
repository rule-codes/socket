#if Completion && os(Linux)
    import Linux_Kernel
    import Testing

    @testable import Socket_Completion

    extension Socket {

        enum Completion {}
    }

    extension Socket.Completion {

        @Suite(.serialized, .enabled(if: Linux.Kernel.IO.Uring.isSupported, "the kernel refuses io_uring"))
        struct Test {}
    }
#endif
