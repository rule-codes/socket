internal import Kernel
internal import Span
internal import Thread_Actor

extension Kernel.Thread.Actor {

    internal func read(
        from descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> Cardinal {
        do throws(Kernel.IO.Read.Error) {
            return try Cardinal(UInt(Kernel.IO.Read.read(descriptor, into: &output)))
        } catch {
            throw Sockets.Error(error)
        }
    }

    internal func write(
        to descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>
    ) throws(Sockets.Error) -> Cardinal {
        do throws(Kernel.IO.Write.Error) {
            return try Cardinal(UInt(Kernel.IO.Write.write(descriptor, from: bytes)))
        } catch {
            throw Sockets.Error(error)
        }
    }

    internal func close(_ descriptor: consuming Kernel.Descriptor) {
        do throws(Kernel.Close.Error) {
            try Kernel.Close.close(consume descriptor)
        } catch {

        }
    }

    internal func connect(
        _ descriptor: borrowing Kernel.Descriptor,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) throws(Sockets.Error) {
        do throws(Kernel.Socket.Error) {
            try POSIX.Kernel.Socket.Connect.connect(descriptor, address: address, length: length)
        } catch {
            throw Sockets.Error(error)
        }
    }

    internal func send(
        on descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) throws(Sockets.Error) -> Cardinal {
        do throws(Kernel.Socket.Error) {
            let count = try POSIX.Kernel.Socket.Send.to(
                descriptor,
                from: bytes,
                address: address,
                addressLength: length
            )
            return Cardinal(UInt(count))
        } catch {
            throw Sockets.Error(error)
        }
    }

    internal func receive(
        on descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> (
        count: Cardinal, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        do throws(Kernel.Socket.Error) {
            let result = try POSIX.Kernel.Socket.Receive.from(descriptor, into: &output)
            return (count: Cardinal(UInt(result.count)), peer: result.address, length: result.addressLength)
        } catch {
            throw Sockets.Error(error)
        }
    }
}
