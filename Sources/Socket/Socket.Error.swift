public import Kernel

extension Socket {

    public enum Error: Swift.Error, Equatable {

        case descriptor(POSIX.Kernel.Descriptor.Validity.Error)

        case registration(Registration)

        case closed(Direction)

        case connectionReset

        case notConnected

        case cancelled

        case ioShutdown

        case timeout

        case unsupported

        case platform(Error::Error.Code)
    }
}

extension Socket.Error {

    package init(_ error: POSIX.Kernel.IO.Read.Error) {
        self.init(code: error.code)
    }

    package init(_ error: POSIX.Kernel.IO.Write.Error) {
        self.init(code: error.code)
    }

    package init(_ error: POSIX.Kernel.Socket.Error) {
        self.init(code: error.code)
    }

    package init(_ error: POSIX.Kernel.File.Control.Error) {
        switch error {
        case .handle(let error):
            self = .descriptor(error)

        case .platform(let error):
            self.init(code: error.code)
        }
    }

    package init(code: Error::Error.Code) {
        self =
            if code == .ECONNRESET {
                .connectionReset
            } else {
                .platform(code)
            }
    }
}
