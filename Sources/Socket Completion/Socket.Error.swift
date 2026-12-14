#if Completion && os(Linux)
    internal import Socket
    internal import Thread_Completion

    extension Socket.Error {

        internal init(_ failure: POSIX.Kernel.Completion.Failure) {
            switch failure {
            case .cancelled:
                self = .cancelled

            case .invalidDescriptor:
                self = .descriptor(.invalid)

            case .tooManyOpen:
                self = .platform(.EMFILE)

            case .platform(let code):
                self.init(code: code)

            case .kernel(let error):
                self.init(error)
            }
        }

        internal init(_ error: POSIX.Kernel.Completion.Error) {
            switch error {
            case .platform(let code):
                self.init(code: code)

            case .invalidDescriptor:
                self = .descriptor(.invalid)

            case .unsupportedPlatform:
                self = .unsupported

            case .submissionQueueFull:
                self = .platform(.EAGAIN)

            case .exhausted:
                self = .platform(.ENOMEM)

            case .invalidSlot:
                self = .platform(.EINVAL)
            }
        }
    }
#endif
