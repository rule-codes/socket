package import Kernel

extension Socket {

    package enum Event {}
}

extension Socket.Event {

    package static func prepare(
        _ descriptor: borrowing Kernel.Descriptor
    ) throws(Socket.Error) {
        do throws(Kernel.File.Control.Error) {
            try Kernel.File.Control.set(descriptor, blocking: .disabled)
        } catch {
            throw Socket.Error(error)
        }
    }

    package static func accept(
        _ listener: borrowing Kernel.Descriptor
    ) throws(Socket.Error) -> Socket.Accepted? {
        let result: ISO.`9945`.Kernel.Socket.Accept.Result
        do throws(Kernel.Socket.Error) {
            result = try Kernel.Socket.Accept.accept(listener)
        } catch {
            if error.code == .EAGAIN || error.code == .EWOULDBLOCK { return nil }
            throw .platform(error.code)
        }
        try prepare(result.descriptor)
        return Socket.Accepted(consume result)
    }

    package static func close(_ descriptor: consuming Kernel.Descriptor) {
        do throws(Kernel.Close.Error) {
            try Kernel.Close.close(consume descriptor)
        } catch {}
    }
}
