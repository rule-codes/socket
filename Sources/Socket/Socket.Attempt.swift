extension Socket {

    package enum Attempt {}
}

#if !os(Windows)
    package import Byte
    package import Cardinal
    import Kernel
    import Kernel_Event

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
                } catch  where error.code == .EAGAIN {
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

        package static func reset(_ descriptor: borrowing Kernel.Descriptor) {
            do throws(Kernel.Socket.Error) {
                try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .linger, value: .enabled(.zero))
            } catch {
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
            } catch  where error.code == .EAGAIN {
                return nil
            } catch  where error.code == .EPIPE {
                throw .right(.writeClosed)
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        private static func drain(_ descriptor: borrowing Kernel.Descriptor) {
            var bytes = InlineArray<16_384, Byte>(repeating: Byte(0))
            var span = bytes.mutableSpan
            for _ in 0..<64 {
                do throws(Kernel.Socket.Error) {
                    guard try Kernel.Socket.Receive.receive(descriptor, into: &span, options: .dontWait) > 0 else { return }
                } catch { return }
            }
        }
    }
#endif

#if os(Windows)
    package import Byte
    package import Cardinal
    package import Kernel

    extension Socket.Attempt {

        private typealias Winsock = Microsoft.Windows32.Kernel.Socket

        package static func prepare(_ descriptor: borrowing Kernel.Socket.Descriptor) throws(Socket.Failure) {
            do throws(Kernel.Socket.Error) {
                try Winsock.setBlocking(descriptor, .disabled)
            } catch {
                throw .right(Socket.Error(error))
            }
        }

        package static func read(
            _ descriptor: borrowing Kernel.Socket.Descriptor,
            into output: inout OutputSpan<Byte>
        ) throws(Socket.Failure) -> Cardinal? {
            do throws(Kernel.Socket.Error) {
                return try Winsock.receive(descriptor, into: &output)
            } catch {
                switch error.code {
                case .WSAEWOULDBLOCK: return nil
                case .WSAESHUTDOWN: throw .right(.readClosed)
                default: throw .right(Socket.Error(error))
                }
            }
        }

        // SOURCE: Microsoft Win32 API, winsock2.h, SO_SNDBUF: while less than the buffer waits, a send is taken whole, whatever its size. So one send takes a piece, or a write would not wait for its reader.
        package static var piece: Int { 65_536 }

        package static func write(
            _ descriptor: borrowing Kernel.Socket.Descriptor,
            _ bytes: Span<Byte>
        ) throws(Socket.Failure) -> Cardinal? {
            do throws(Kernel.Socket.Error) {
                return try Winsock.send(descriptor, from: bytes.extracting(first: piece))
            } catch {
                return try refused(error)
            }
        }

        package static func send(
            _ descriptor: borrowing Kernel.Socket.Descriptor,
            _ bytes: Span<Byte>,
            to address: Socket.Address
        ) throws(Socket.Failure) -> Cardinal? {
            do throws(Kernel.Socket.Error) {
                return try Winsock.send(descriptor, from: bytes, to: address.storage)
            } catch {
                return try refused(error)
            }
        }

        private static func refused(_ error: Kernel.Socket.Error) throws(Socket.Failure) -> Cardinal? {
            switch error.code {
            case .WSAEWOULDBLOCK: return nil
            case .WSAESHUTDOWN, .WSAECONNABORTED: throw .right(.writeClosed)
            default: throw .right(Socket.Error(error))
            }
        }

        package static func receive(
            _ descriptor: borrowing Kernel.Socket.Descriptor,
            into output: inout OutputSpan<Byte>
        ) throws(Socket.Failure) -> Socket.Datagram? {
            while true {
                do throws(Kernel.Socket.Error) {
                    let received = try Winsock.datagram(descriptor, into: &output)
                    return Socket.Datagram(peer: Socket.Address(received.address), isTruncated: received.isTruncated)
                } catch {
                    if error.code == .WSAEWOULDBLOCK { return nil }
                    // SOURCE: Microsoft Win32 API, winsock2.h, recvfrom: an earlier datagram that found no receiver fails a later receive with WSAECONNRESET.
                    if error.code == .WSAECONNRESET, try peer(descriptor) == nil { continue }
                    throw .right(Socket.Error(error))
                }
            }
        }

        package static func accept(
            _ descriptor: borrowing Kernel.Socket.Descriptor
        ) throws(Socket.Failure) -> Socket.Accept.Result? {
            while true {
                do throws(Kernel.Socket.Error) {
                    return try Winsock.Accept.accept(descriptor)
                } catch  where error.code == .WSAECONNRESET {
                    continue
                } catch  where error.code == .WSAEWOULDBLOCK {
                    return nil
                } catch {
                    throw .right(Socket.Error(error))
                }
            }
        }

        package static func connect(
            _ descriptor: borrowing Kernel.Socket.Descriptor,
            to address: Socket.Address,
            started: inout Bool
        ) throws(Socket.Failure) -> Void? {
            do throws(Kernel.Socket.Error) {
                if !started {
                    started = true
                    switch try Kernel.Socket.Connect.start(descriptor, address: address.storage) {
                    case .connected: return ()
                    case .pending: return nil
                    }
                }
                try Kernel.Socket.Connect.finish(descriptor)
            } catch {
                throw .right(Socket.Error(error))
            }
            return try peer(descriptor) == nil ? nil : ()
        }

        package static func address(_ descriptor: borrowing Kernel.Socket.Descriptor) throws(Socket.Failure) -> Socket.Address? {
            do throws(Kernel.Socket.Error) {
                return Socket.Address(try Kernel.Socket.Name.local(descriptor))
            } catch {
                throw .right(Socket.Error(error))
            }
        }

        package static func peer(_ descriptor: borrowing Kernel.Socket.Descriptor) throws(Socket.Failure) -> Socket.Address? {
            do throws(Kernel.Socket.Error) {
                return Socket.Address(try Kernel.Socket.Name.peer(descriptor))
            } catch {
                guard error.code == .WSAENOTCONN || error.code == .WSAEINVAL else { throw .right(Socket.Error(error)) }
                return nil
            }
        }

        package static func reset(_ descriptor: borrowing Kernel.Socket.Descriptor) {
            do throws(Kernel.Socket.Error) {
                try Winsock.setLinger(descriptor, seconds: 0)
            } catch {
            }
        }

        // SOURCE: Microsoft Win32 API, winsock2.h, shutdown: after SD_RECEIVE a byte that arrives resets the connection, and with it the other direction. So the end of reading only empties what has arrived.
        package static func end(_ descriptor: borrowing Kernel.Socket.Descriptor, _ how: Kernel.Socket.Shutdown.How) {
            guard how == .read else {
                do throws(Kernel.Socket.Shutdown.Error) {
                    try Winsock.shutdown(descriptor, how: how)
                } catch {
                }
                return
            }
            withUnsafeTemporaryAllocation(of: Byte.self, capacity: 1 << 14) { buffer in
                for _ in 0..<64 {
                    var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
                    do throws(Kernel.Socket.Error) {
                        guard try Winsock.receive(descriptor, into: &output) > .zero else { return }
                    } catch { return }
                }
            }
        }
    }
#endif
