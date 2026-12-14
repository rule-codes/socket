#if Event
    package import Socket
    package import Thread_Event

    extension Socket.Error {

        package init(_ failure: POSIX.Kernel.Event.Failure) {
            switch failure {
            case .left(.cancelled):
                self = .cancelled

            case .left(.shutdown):
                self = .ioShutdown

            case .left(.timeout):
                self = .timeout

            case .right(let error):
                switch error {
                case .platform(let code):
                    self.init(code: code)

                case .invalidDescriptor:
                    self = .descriptor(.invalid)

                case .alreadyRegistered:
                    self = .registration(.duplicate)

                case .notRegistered:
                    self = .registration(.missing)

                case .deregistered:
                    self = .registration(.removed)

                case .readClosed:
                    self = .closed(.read)

                case .writeClosed:
                    self = .closed(.write)

                case .notConnected:
                    self = .notConnected
                }
            }
        }
    }
#endif
