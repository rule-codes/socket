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

    internal static func close(_ descriptor: consuming Kernel::Kernel.Descriptor) {
        do throws(Kernel::Kernel.Close.Error) {
            try Kernel::Kernel.Close.close(consume descriptor)
        } catch {}
    }
}
