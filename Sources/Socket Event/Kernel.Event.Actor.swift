#if Event
    internal import Kernel
    internal import Socket
    internal import Span
    internal import Thread_Event

    extension Kernel.Event.Actor {

        internal func open(
            _ descriptor: consuming Kernel.Descriptor
        ) throws(Socket.Error) -> Socket.Handle {
            let registration: Registration
            do throws(Kernel.Event.Failure) {
                registration = try register(lent: descriptor)
            } catch {
                Socket.Event.close(consume descriptor)
                throw Socket.Error(error)
            }
            return Socket.Handle(descriptor: consume descriptor, registration: consume registration)
        }

        internal func close(_ handle: consuming Socket.Handle) {
            let descriptor = handle.descriptor
            if let registration = handle.registration {
                deregister(consume registration, lent: descriptor)
            }
            Socket.Event.close(consume descriptor)
        }

        internal func wait(
            on handle: borrowing Socket.Handle,
            interest: Kernel.Event.Interest
        ) async throws(Kernel.Event.Failure) {
            switch handle.registration {
            case .some(let registration):
                do throws(Kernel.Event.Failure) {
                    try await wait(registration, for: interest)
                } catch .right(.alreadyRegistered) {
                    let id = try register(handle.descriptor, interest: interest)
                    defer { deregister(id) }
                    try await wait(for: id, interest: interest)
                }

            case .none:
                throw .right(.notRegistered)
            }
        }

        internal func read(
            from handle: borrowing Socket.Handle,
            into output: inout Span<Byte>.Output
        ) async throws(Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(Kernel.IO.Read.Error) {
                    return try Kernel.IO.Read.read(handle.descriptor, into: &output)
                } catch .blocking(.wouldBlock) {
                    try await wait(on: handle, interest: .read)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func write(
            to handle: borrowing Socket.Handle,
            from bytes: Span<Byte>
        ) async throws(Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(Kernel.IO.Write.Error) {
                    return try Kernel.IO.Write.write(handle.descriptor, from: bytes)
                } catch .blocking(.wouldBlock) {
                    try await wait(on: handle, interest: .write)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func accept(
            on handle: borrowing Socket.Handle
        ) async throws(Socket.Error) -> Socket.Accepted {
            while true {
                if let result = try Socket.Event.accept(handle.descriptor) { return result }
                do throws(Kernel.Event.Failure) {
                    try await wait(on: handle, interest: .read)
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func connect(
            _ handle: borrowing Socket.Handle,
            to address: Kernel.Socket.Address.Storage,
            length: Kernel.Socket.Address.Length
        ) async throws(Socket.Error) {
            try await Socket.TCP.Connection.connect(
                handle,
                to: address,
                length: length,
                ready: { handle, interest throws(Socket.Error) in
                    do throws(Kernel.Event.Failure) {
                        try await self.wait(on: handle, interest: interest)
                    } catch {
                        throw Socket.Error(error)
                    }
                }
            )
        }

        internal func send(
            on handle: borrowing Socket.Handle,
            from bytes: Span<Byte>,
            to address: Kernel.Socket.Address.Storage,
            length: Kernel.Socket.Address.Length
        ) async throws(Kernel.Event.Failure) -> Cardinal {
            while true {
                do throws(Kernel.Socket.Error) {
                    return try Kernel.Socket.Send.to(
                        handle.descriptor,
                        from: bytes,
                        address: address,
                        addressLength: length
                    )
                } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                    try await wait(on: handle, interest: .write)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }

        internal func receive(
            on handle: borrowing Socket.Handle,
            into output: inout Span<Byte>.Output
        ) async throws(Kernel.Event.Failure) -> (
            count: Cardinal,
            peer: Kernel.Socket.Address.Storage,
            length: Kernel.Socket.Address.Length
        ) {
            while true {
                do throws(Kernel.Socket.Error) {
                    let result = try Kernel.Socket.Receive.from(
                        handle.descriptor,
                        into: &output
                    )
                    return (
                        count: result.count,
                        peer: result.address,
                        length: result.addressLength
                    )
                } catch  where (error.code == .EAGAIN || error.code == .EWOULDBLOCK) {
                    try await wait(on: handle, interest: .read)
                } catch {
                    throw .right(.platform(error.code))
                }
            }
        }
    }
#endif
