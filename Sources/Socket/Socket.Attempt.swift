#if !os(Windows)
    package import Byte
    package import Cardinal
    import Kernel
    import Kernel_Event

    extension Socket {

        package enum Attempt {}
    }

    extension Socket.Attempt {

        package static func prepare(_ descriptor: borrowing Kernel.Descriptor) throws(Socket.Failure) {
            do throws(Kernel.File.Control.Error) {
                try Kernel.File.Control.set(descriptor, blocking: .disabled)
            } catch {
                switch error {
                case .handle: throw .right(.invalidDescriptor)
                case .platform(let error): throw .right(.platform(error.code))
                }
            }
        }

        package static func read(
            _ descriptor: borrowing Kernel.Descriptor,
            into output: inout OutputSpan<Byte>
        ) throws(Socket.Failure) -> Cardinal? {
            do throws(Kernel.IO.Read.Error) {
                return try Kernel.IO.Read.read(descriptor, into: &output)
            } catch .blocking(.wouldBlock) {
                return nil
            } catch {
                throw .right(error.code == .EPIPE ? .readClosed : .platform(error.code))
            }
        }

        package static func write(
            _ descriptor: borrowing Kernel.Descriptor,
            _ bytes: Span<Byte>
        ) throws(Socket.Failure) -> Cardinal? {
            try attempt { () throws(Kernel.Socket.Error) in try Kernel.Socket.Send.send(descriptor, from: bytes, options: options) }
        }

        package static func send(
            _ descriptor: borrowing Kernel.Descriptor,
            _ bytes: Span<Byte>,
            to address: Socket.Address
        ) throws(Socket.Failure) -> Cardinal? {
            try attempt { () throws(Kernel.Socket.Error) in
                try Kernel.Socket.Send.to(
                    descriptor,
                    from: bytes,
                    address: address.storage,
                    addressLength: address.length,
                    options: options
                )
            }
        }

        package static func receive(
            _ descriptor: borrowing Kernel.Descriptor,
            into output: inout OutputSpan<Byte>
        ) throws(Socket.Failure) -> Socket.Datagram? {
            try attempt { () throws(Kernel.Socket.Error) in
                let received = try ISO.`9945`.Kernel.Socket.Receive.datagram(descriptor, into: &output)
                return Socket.Datagram(peer: Socket.Address(received.address), isTruncated: received.isTruncated)
            }
        }

        package static func accept(
            _ descriptor: borrowing Kernel.Descriptor
        ) throws(Socket.Failure) -> ISO.`9945`.Kernel.Socket.Accept.Result? {
            while true {
                do throws(Kernel.Socket.Error) {
                    return try Kernel.Socket.Accept.accept(descriptor)
                } catch  where error.code == .ECONNABORTED {
                    continue
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    return nil
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
            }
        }

        package static func connect(
            _ descriptor: borrowing Kernel.Descriptor,
            to address: Socket.Address,
            started: inout Bool
        ) throws(Socket.Failure) -> Void? {
            do throws(Kernel.Socket.Error) {
                if !started {
                    started = true
                    switch try Kernel.Socket.Connect.start(descriptor, address: address.storage, length: address.length) {
                    case .connected: return ()
                    case .pending: return nil
                    }
                }
                try Kernel.Socket.Connect.finish(descriptor)
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
            do throws(Kernel.Socket.Error) {
                _ = try Kernel.Socket.Name.peer(descriptor)
                return ()
            } catch  where error.code == .ENOTCONN {
                return nil
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        package static func address(_ descriptor: borrowing Kernel.Descriptor) throws(Socket.Failure) -> Socket.Address? {
            do throws(Kernel.Socket.Error) {
                return Socket.Address(try Kernel.Socket.Name.local(descriptor).address)
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        package static func peer(_ descriptor: borrowing Kernel.Descriptor) throws(Socket.Failure) -> Socket.Address? {
            do throws(Kernel.Socket.Error) {
                return Socket.Address(try Kernel.Socket.Name.peer(descriptor).address)
            } catch {
                guard error.code == .ENOTCONN || error.code == .EINVAL else { throw .right(Kernel.Event.Error(error)) }
                return nil
            }
        }

        package static func end(_ descriptor: borrowing Kernel.Descriptor, _ how: Kernel.Socket.Shutdown.How) {
            if how == .read { drain(descriptor) }
            do throws(Kernel.Socket.Shutdown.Error) {
                try Kernel.Socket.Shutdown.shutdown(descriptor, how: how)
            } catch {
            }
            if how == .read { drain(descriptor) }
        }
    }

    extension Socket.Attempt {

        private static var options: ISO.`9945`.Kernel.Socket.Message.Options {
            #if canImport(Darwin)
                []
            #else
                .noSignal
            #endif
        }

        private static func attempt<Value>(
            _ body: () throws(Kernel.Socket.Error) -> Value
        ) throws(Socket.Failure) -> Value? {
            do throws(Kernel.Socket.Error) {
                return try body()
            } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                return nil
            } catch  where error.code == .EPIPE {
                throw .right(.writeClosed)
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        private static func drain(_ descriptor: borrowing Kernel.Descriptor) {
            withUnsafeTemporaryAllocation(of: Byte.self, capacity: 1 << 14) { buffer in
                unsafe buffer.initialize(repeating: Byte(0))
                var span = unsafe buffer.mutableSpan
                for _ in 0..<64 {
                    do throws(Kernel.Socket.Error) {
                        guard try Kernel.Socket.Receive.receive(descriptor, into: &span, options: .dontWait) > 0 else { return }
                    } catch { return }
                }
            }
        }
    }
#endif
