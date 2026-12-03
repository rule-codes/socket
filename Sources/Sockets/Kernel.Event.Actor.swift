internal import IO_Kernel
internal import Kernel
internal import Span

extension Kernel.Event.Actor {

    internal func read(
        from descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Kernel.Event.Failure) -> Cardinal {
        let registration = try register(descriptor)
        while true {
            do throws(Kernel.IO.Read.Error) {
                return try Cardinal(UInt(Kernel.IO.Read.read(descriptor, into: &output)))
            } catch .blocking(.wouldBlock) {
                try await wait(for: registration, interest: .read)
            } catch {
                throw .right(.platform(error.code))
            }
        }
    }

    internal func write(
        to descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>
    ) async throws(Kernel.Event.Failure) -> Cardinal {
        let registration = try register(descriptor)
        while true {
            do throws(Kernel.IO.Write.Error) {
                return try Cardinal(UInt(Kernel.IO.Write.write(descriptor, from: bytes)))
            } catch .blocking(.wouldBlock) {
                try await wait(for: registration, interest: .write)
            } catch {
                throw .right(.platform(error.code))
            }
        }
    }

    internal func ready(
        from descriptor: borrowing Kernel.Descriptor,
        interest: Kernel.Event.Interest
    ) async throws(Kernel.Event.Failure) {
        let registration = try register(descriptor)
        try await wait(for: registration, interest: interest)
    }

    internal func send(
        on descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) async throws(Kernel.Event.Failure) -> Cardinal {
        let registration = try register(descriptor)
        while true {
            do throws(Kernel.Socket.Error) {
                let count = try POSIX.Kernel.Socket.Send.to(
                    descriptor,
                    from: bytes,
                    address: address,
                    addressLength: length
                )
                return Cardinal(UInt(count))
            } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                try await wait(for: registration, interest: .write)
            } catch {
                throw .right(.platform(error.code))
            }
        }
    }

    internal func receive(
        on descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Kernel.Event.Failure) -> (
        count: Cardinal,
        peer: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) {
        let registration = try register(descriptor)
        while true {
            do throws(Kernel.Socket.Error) {
                let result = try POSIX.Kernel.Socket.Receive.from(
                    descriptor,
                    into: &output
                )
                return (
                    count: Cardinal(UInt(result.count)),
                    peer: result.address,
                    length: result.addressLength
                )
            } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                try await wait(for: registration, interest: .read)
            } catch {
                throw .right(.platform(error.code))
            }
        }
    }

    internal func close(_ descriptor: consuming Kernel.Descriptor) {
        deregister(Kernel.Event.ID(descriptor: descriptor))
        Sockets.Event.close(consume descriptor)
    }
}
