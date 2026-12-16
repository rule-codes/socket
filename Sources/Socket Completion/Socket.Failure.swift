#if Completion && os(Linux)
    import Kernel
    import Kernel_Completion
    import Socket
    import Thread_Completion
    import Thread_Event

    extension Socket.Failure {

        init(_ failure: Kernel.Completion.Failure) {
            switch failure {
            case .cancelled: self = .left(.cancelled)
            case .shutdown: self = .left(.shutdown)
            case .invalidDescriptor: self = .right(.invalidDescriptor)
            case .tooManyOpen: self = .right(.platform(.EMFILE))
            case .platform(let code): self = .right(.platform(code))
            case .kernel(let error): self.init(error)
            }
        }

        init(_ error: Kernel.Completion.Error) {
            switch error {
            case .platform(let code): self = .right(.platform(code))
            case .invalidDescriptor: self = .right(.invalidDescriptor)
            case .unsupportedPlatform: self = .right(.platform(.ENOTSUP))
            case .submissionQueueFull: self = .right(.platform(.EAGAIN))
            case .exhausted: self = .right(.platform(.ENOBUFS))
            case .invalidSlot: self = .right(.platform(.EINVAL))
            }
        }
    }
#endif
