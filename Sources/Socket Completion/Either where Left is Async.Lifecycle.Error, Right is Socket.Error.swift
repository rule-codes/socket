#if Completion && os(Windows)
    import Async_Lifecycle
    import Either
    import Kernel
    import Kernel_Completion
    import Socket
    import Thread_Completion

    extension Either where Left == Async.Lifecycle.Error, Right == Socket.Error {

        init(_ failure: Kernel.Completion.Failure) {
            switch failure {
            case .cancelled: self = .left(.cancelled)
            case .shutdown: self = .left(.shutdown)
            case .invalidDescriptor: self = .right(.invalidDescriptor)
            case .tooManyOpen: self = .right(.platform(.WSAEMFILE))
            case .platform(let code): self = .right(.platform(code.winsock))
            case .kernel(let error): self.init(error)
            }
        }

        init(_ error: Kernel.Completion.Error) {
            switch error {
            case .platform(let code): self = .right(.platform(code.winsock))
            case .invalidDescriptor: self = .right(.invalidDescriptor)
            case .unsupportedPlatform: self = .right(.platform(.notSupported))
            case .submissionQueueFull: self = .right(.platform(.WSAENOBUFS))
            }
        }
    }
#endif
