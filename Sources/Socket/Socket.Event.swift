package import Kernel

extension Socket {

    package enum Event {}
}

extension Socket.Event {

    package static func prepare(
        _ descriptor: borrowing POSIX.Kernel.Descriptor
    ) throws(Socket.Error) {
        do throws(POSIX.Kernel.File.Control.Error) {
            try POSIX.Kernel.File.Control.set(descriptor, blocking: .disabled)
        } catch {
            throw Socket.Error(error)
        }
    }

    package static func accept(
        _ listener: borrowing POSIX.Kernel.Descriptor
    ) throws(Socket.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result? {
        let result: ISO.`9945`.Kernel.Socket.Accept.Result
        do throws(POSIX.Kernel.Socket.Error) {
            result = try POSIX.Kernel.Socket.Accept.accept(listener)
        } catch {
            if error.code == .EAGAIN || error.code == .EWOULDBLOCK { return nil }
            throw .platform(error.code)
        }
        try prepare(result.descriptor)
        return consume result
    }

    package static func close(_ descriptor: consuming POSIX.Kernel.Descriptor) {
        do throws(POSIX.Kernel.Close.Error) {
            try POSIX.Kernel.Close.close(consume descriptor)
        } catch {}
    }
}
