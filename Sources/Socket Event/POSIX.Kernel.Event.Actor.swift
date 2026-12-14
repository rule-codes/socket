#if Event
    internal import Kernel
    internal import Socket
    internal import Span
    internal import Thread_Event

    extension POSIX.Kernel.Event.Actor {

        internal func read(
            from descriptor: borrowing POSIX.Kernel.Descriptor,
            into output: inout Span<Byte>.Output
        ) async throws(POSIX.Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(POSIX.Kernel.IO.Read.Error) {
                    return try POSIX.Kernel.IO.Read.read(descriptor, into: &output)
                } catch .blocking(.wouldBlock) {
                    try await wait(on: descriptor, interest: .read)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func write(
            to descriptor: borrowing POSIX.Kernel.Descriptor,
            from bytes: Span<Byte>
        ) async throws(POSIX.Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(POSIX.Kernel.IO.Write.Error) {
                    return try POSIX.Kernel.IO.Write.write(descriptor, from: bytes)
                } catch .blocking(.wouldBlock) {
                    try await wait(on: descriptor, interest: .write)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func accept(
            on descriptor: borrowing POSIX.Kernel.Descriptor
        ) async throws(Socket.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result {
            while true {
                if let result = try Socket.Event.accept(descriptor) { return result }
                do throws(POSIX.Kernel.Event.Failure) {
                    try await wait(on: descriptor, interest: .read)
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func send(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            from bytes: Span<Byte>,
            to address: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length
        ) async throws(POSIX.Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(POSIX.Kernel.Socket.Error) {
                    return try POSIX.Kernel.Socket.Send.to(
                        descriptor,
                        from: bytes,
                        address: address,
                        addressLength: length
                    )
                } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                    try await wait(on: descriptor, interest: .write)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func receive(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            into output: inout Span<Byte>.Output
        ) async throws(POSIX.Kernel.Event.Failure) -> (
            count: Cardinal,
            peer: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length
        ) {
            while true {
                do throws(POSIX.Kernel.Socket.Error) {
                    let result = try POSIX.Kernel.Socket.Receive.from(
                        descriptor,
                        into: &output
                    )
                    return (
                        count: result.count,
                        peer: result.address,
                        length: result.addressLength
                    )
                } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                    try await wait(on: descriptor, interest: .read)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func close(_ descriptor: consuming POSIX.Kernel.Descriptor) {
            Socket.Event.close(consume descriptor)
        }
    }
#endif
