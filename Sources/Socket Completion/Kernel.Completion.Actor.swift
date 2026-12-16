#if Completion && os(Linux)
    import Byte
    import Cardinal
    @_spi(Syscall) import Kernel
    import Kernel_Completion
    import Kernel_Event
    import Socket
    import Thread_Completion
    import Thread_Event
    import Thread_Lease

    extension Kernel.Completion.Actor {

        func wait(for interest: Kernel.Event.Interest, on socket: Socket.Completion) async throws(Socket.Failure) {
            do throws(Kernel.Completion.Failure) {
                try await submit(.readiness(events: interest), on: socket.descriptor) { event throws(Kernel.Completion.Failure) in
                    if let error = event.result.failure { throw Kernel.Completion.Failure(error) }
                }
            } catch {
                throw Socket.Failure(error)
            }
        }

        func accept(on socket: Socket.Completion) async throws(Socket.Failure) -> ISO.`9945`.Kernel.Socket.Accept.Result {
            while true {
                let series = try series(socket.accepting, .accept, on: socket.descriptor)
                socket.accepting = series
                guard let event = try await event(of: series) else { continue }
                if let error = event.result.failure {
                    if error.code == .ECONNABORTED { continue }
                    throw .right(.platform(error.code))
                }
                guard let value = event.result.value else {
                    preconditionFailure("a completion without a failure carries a value")
                }
                let descriptor = Kernel.Descriptor(_rawValue: value)
                let peer: (address: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length)
                do throws(Kernel.Socket.Error) {
                    let name = try Kernel.Socket.Name.peer(descriptor)
                    peer = (name.address, name.length)
                } catch {
                    continue
                }
                return ISO.`9945`.Kernel.Socket.Accept.Result(descriptor: descriptor, address: peer.address, length: peer.length)
            }
        }

        func read(from socket: Socket.Completion, into output: inout OutputSpan<Byte>) async throws(Socket.Failure) -> Cardinal {
            if socket.rest == nil {
                let received: Kernel.Lease?
                do throws(Socket.Failure) {
                    guard group != .none else { throw .right(.platform(.ENOBUFS)) }
                    received = try await lease(from: socket)
                } catch .right(.platform(.ENOBUFS)) {
                    return try await socket.perform(for: .read) { descriptor throws(Socket.Failure) in
                        try Socket.Attempt.read(descriptor, into: &output)
                    }
                }
                switch consume received {
                case .none:
                    return .zero

                case .some(let lease):
                    socket.rest = .some(lease)
                    socket.offset = 0
                }
            }
            guard let lease = socket.rest.take() else { return .zero }
            let count = min(output.freeCapacity, lease.count - socket.offset)
            Self.copy(socket.offset..<socket.offset + count, of: lease, into: &output)
            socket.offset += count
            if socket.offset < lease.count { socket.rest = .some(lease) }
            return Cardinal(UInt(count))
        }

        private static func copy(_ range: Range<Int>, of lease: borrowing Kernel.Lease, into output: inout OutputSpan<Byte>) {
            let bytes = lease.span
            for index in range { output.append(bytes[index]) }
        }

        func lease(from socket: Socket.Completion) async throws(Socket.Failure) -> sending Kernel.Lease? {
            while true {
                let series = try series(
                    socket.receiving,
                    .receive(address: 0, length: 0),
                    on: socket.descriptor,
                    group: group,
                    flags: .bufferSelect
                )
                socket.receiving = series
                guard let event = try await event(of: series) else { continue }
                if let error = event.result.failure { throw .right(.platform(error.code)) }
                guard event.result.value != 0 else { return nil }
                do throws(Kernel.Lease.Error) {
                    return try lease(event)
                } catch {
                    throw .right(.platform(.ENOMEM))
                }
            }
        }

        func lend(_ lease: inout Kernel.Lease, to socket: Socket.Completion) async throws(Socket.Failure) -> Cardinal {
            while true {
                let event: Kernel.Completion.Event
                do throws(Kernel.Completion.Failure) {
                    event = try await send(&lease, on: socket.descriptor)
                } catch {
                    throw Socket.Failure(error)
                }
                guard let error = event.result.failure else { return Cardinal(UInt(event.result.value ?? 0)) }
                switch error.code {
                case .EAGAIN, .EWOULDBLOCK: try await wait(for: .write, on: socket)
                case .EPIPE: throw .right(.writeClosed)
                default: throw .right(.platform(error.code))
                }
            }
        }
    }

    extension Kernel.Completion.Actor {

        private func series(
            _ current: Series?,
            _ opcode: Kernel.Completion.Submission.Opcode,
            on descriptor: borrowing Kernel.Descriptor,
            group: Kernel.Completion.Buffer.Group = .none,
            flags: Kernel.Completion.Submission.Options = []
        ) throws(Socket.Failure) -> Series {
            guard !Task.isCancelled else { throw .left(.cancelled) }
            if let current, !current.isFinished { return current }
            do throws(Kernel.Completion.Failure) {
                return try start(opcode, on: descriptor, group: group, flags: flags)
            } catch {
                throw Socket.Failure(error)
            }
        }

        private func event(of series: Series) async throws(Socket.Failure) -> Kernel.Completion.Event? {
            do throws(Kernel.Completion.Failure) {
                return try await next(series)
            } catch .cancelled where !Task.isCancelled {
                return nil
            } catch {
                throw Socket.Failure(error)
            }
        }
    }
#endif
