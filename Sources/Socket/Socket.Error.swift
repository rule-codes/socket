#if os(Windows)
    public import Async_Lifecycle
    public import Either
    public import Kernel

    extension Socket {

        public typealias Failure = Either<Async.Lifecycle.Error, Socket.Error>

        public enum Error: Swift.Error, Equatable, Hashable {

            case platform(Error::Error.Code)

            case invalidDescriptor

            case readClosed

            case writeClosed

            case notConnected
        }
    }

    extension Socket.Error {

        init(_ error: Kernel.Socket.Error) {
            self = .platform(error.code)
        }
    }
#else
    public import Kernel
    public import Kernel_Event
    public import Thread_Event

    extension Socket {

        public typealias Failure = Kernel.Event.Failure

        public typealias Error = Kernel.Event.Error
    }
#endif
