internal import Kernel

extension Sockets {

    internal enum Event {}
}

extension Sockets.Event {

    internal static func prepare(
        _ descriptor: borrowing Kernel::Kernel.Descriptor
    ) throws(Sockets.Error) {
        do throws(Kernel::Kernel.File.Control.Error) {
            try Kernel::Kernel.File.Control.set(descriptor, blocking: .disabled)
        } catch {
            throw Sockets.Error(error)
        }
    }

    /// Accepts one pending connection as a non-blocking descriptor; nil when none is pending.
    internal static func accept(
        _ listener: borrowing Kernel::Kernel.Descriptor
    ) throws(Sockets.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result? {
        let result: ISO.`9945`.Kernel.Socket.Accept.Result
        do throws(Kernel::Kernel.Socket.Error) {
            result = try POSIX.Kernel.Socket.Accept.accept(listener)
        } catch {
            if error.code == .EAGAIN || error.code == .EWOULDBLOCK { return nil }
            throw .platform(error.code)
        }
        try prepare(result.descriptor)
        return consume result
    }

    internal static func close(_ descriptor: consuming Kernel::Kernel.Descriptor) {
        do throws(Kernel::Kernel.Close.Error) {
            try Kernel::Kernel.Close.close(consume descriptor)
        } catch {}
    }
}
