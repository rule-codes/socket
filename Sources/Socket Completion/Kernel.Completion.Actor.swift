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
                let current = socket.state.withLock { $0.accepting }
                let series = try series(current, .accept, on: socket.descriptor)
                if series !== current { socket.state.withLock { $0.accepting = series } }
                guard let event = try await event(of: series) else { continue }
                guard let value = event.result.value else {
                    guard let error = event.result.failure, error.code != .ECONNABORTED else { continue }
                    throw .right(.platform(error.code))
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
            if let count = Self.move(from: socket, into: &output) { return count }
            let received: Kernel.Lease?
            do throws(Socket.Failure) {
                guard group != .none else { throw .right(.platform(.ENOBUFS)) }
                received = try await lease(from: socket)
            } catch .right(.platform(.ENOBUFS)) {
                return try await socket.perform(for: .read) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.read(descriptor, into: &output)
                }
            }
            guard let lease = consume received else { return .zero }
            var rest = Socket.Completion.Rest(lease)
            let count = rest.move(into: &output)
            socket.keep(rest)
            return count
        }

        private static func move(from socket: Socket.Completion, into output: inout OutputSpan<Byte>) -> Cardinal? {
            guard var rest = socket.state.withLock({ $0.rest.take() }) else { return nil }
            let count = rest.move(into: &output)
            socket.keep(rest)
            return count
        }

        func lease(from socket: Socket.Completion) async throws(Socket.Failure) -> sending Kernel.Lease? {
            while true {
                let current = socket.state.withLock { $0.receiving }
                let series = try series(
                    current,
                    .receive(address: 0, length: 0),
                    on: socket.descriptor,
                    group: group,
                    flags: .bufferSelect
                )
                if series !== current { socket.state.withLock { $0.receiving = series } }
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
                guard let error = event.result.failure else { return Cardinal(UInt(event.result.value?.magnitude ?? 0)) }
                switch error.code {
                case .EAGAIN: try await wait(for: .write, on: socket)

                case .EOPNOTSUPP:
                    return try await socket.perform(for: .write) { descriptor throws(Socket.Failure) in
                        try Socket.Attempt.write(descriptor, lease.span)
                    }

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
