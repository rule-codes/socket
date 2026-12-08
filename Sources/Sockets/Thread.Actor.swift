internal import Kernel
internal import POSIX_Kernel_Poll
internal import Span
internal import Thread

// The blocking backend: every socket is non-blocking, and an operation that would block waits in poll on this
// actor's own thread.
extension Thread.Actor {

    internal func read(
        from descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.IO.Read.Error) {
                return try Kernel.IO.Read.read(descriptor, into: &output)
            } catch .blocking(.wouldBlock) {
                try wait(on: descriptor, interest: .read)
            } catch {
                throw Sockets.Error(error)
            }
        }
    }

    internal func write(
        to descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.IO.Write.Error) {
                return try Kernel.IO.Write.write(descriptor, from: bytes)
            } catch .blocking(.wouldBlock) {
                try wait(on: descriptor, interest: .write)
            } catch {
                throw Sockets.Error(error)
            }
        }
    }

    internal func close(_ descriptor: consuming Kernel.Descriptor) {
        Sockets.Event.close(consume descriptor)
    }

    internal func accept(
        on descriptor: borrowing Kernel.Descriptor
    ) throws(Sockets.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result {
        while true {
            if let result = try Sockets.Event.accept(descriptor) { return result }
            try wait(on: descriptor, interest: .read)
        }
    }

    internal func connect(
        _ descriptor: borrowing Kernel.Descriptor,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) {
        try await Sockets.TCP.Connection.connect(
            descriptor,
            to: address,
            length: length,
            ready: { descriptor, interest throws(Sockets.Error) in
                try self.wait(on: descriptor, interest: interest)
            }
        )
    }

    internal func send(
        on descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.Socket.Error) {
                return try POSIX.Kernel.Socket.Send.to(
                    descriptor,
                    from: bytes,
                    address: address,
                    addressLength: length
                )
            } catch where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                try wait(on: descriptor, interest: .write)
            } catch {
                throw Sockets.Error(error)
            }
        }
    }

    internal func receive(
        on descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> (
        count: Cardinal, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        while true {
            do throws(Kernel.Socket.Error) {
                let result = try POSIX.Kernel.Socket.Receive.from(descriptor, into: &output)
                return (count: result.count, peer: result.address, length: result.addressLength)
            } catch where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                try wait(on: descriptor, interest: .read)
            } catch {
                throw Sockets.Error(error)
            }
        }
    }

    private func wait(
        on descriptor: borrowing Kernel.Descriptor,
        interest: Kernel.Event.Interest
    ) throws(Sockets.Error) {
        let events: POSIX.Kernel.Poll.Events = interest.contains(.write) ? .output : .input
        var entries = [POSIX.Kernel.Poll.Entry(descriptor, requested: events)]
        do throws(Error::Error) {
            _ = try POSIX.Kernel.Poll.poll(&entries, timeout: -1)
        } catch {
            throw .platform(error.code)
        }
    }
}
