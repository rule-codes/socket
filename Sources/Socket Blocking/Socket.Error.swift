#if Blocking
    internal import Kernel
    internal import Socket

    extension Socket.Error {

        internal init(_ error: POSIX.Kernel.Event.Driver.Error) {
            switch error {
            case .platform(let code):
                self.init(code: code)

            case .invalidDescriptor:
                self = .descriptor(.invalid)

            case .notRegistered:
                self = .registration(.missing)

            case .unsupportedPlatform:
                self = .platform(.ENOTSUP)
            }
        }
    }
#endif
