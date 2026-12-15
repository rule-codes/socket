#if Completion && os(Linux)
    @_spi(Syscall) internal import Kernel
    internal import Socket
    internal import Span
    internal import Thread_Completion

    extension POSIX.Kernel.Completion.Actor {

        internal func open(_ descriptor: consuming POSIX.Kernel.Descriptor) -> Socket.Handle {
            Socket.Handle(descriptor: consume descriptor, completion: Socket.Handle.Completion())
        }

        internal func close(_ handle: consuming Socket.Handle) async {
            if let state = handle.completion {
                state.rest = nil
                if let series = state.accept.take() {
                    await abandon(series)
                }
                if let series = state.receive.take() {
                    await abandon(series)
                }
            }
            let descriptor = handle.descriptor
            Socket.Event.close(consume descriptor)
        }
    }

    extension POSIX.Kernel.Completion.Actor {

        private func perform(
            _ opcode: POSIX.Kernel.Completion.Submission.Opcode,
            on descriptor: borrowing POSIX.Kernel.Descriptor
        ) async throws(Socket.Error) -> POSIX.Kernel.Completion.Event {
            do throws(POSIX.Kernel.Completion.Failure) {
                return try await submit(opcode, on: descriptor) {
                    event throws(POSIX.Kernel.Completion.Failure) in event
                }
            } catch {
                throw Socket.Error(error)
            }
        }

        private func ready(
            _ descriptor: borrowing POSIX.Kernel.Descriptor,
            for interest: POSIX.Kernel.Event.Interest
        ) async throws(Socket.Error) {
            let event = try await perform(.readiness(events: interest), on: descriptor)
            if let failure = event.result.failure {
                throw Socket.Error(code: failure.code)
            }
        }

        private func transfer(
            _ opcode: POSIX.Kernel.Completion.Submission.Opcode,
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            waiting interest: POSIX.Kernel.Event.Interest
        ) async throws(Socket.Error) -> Cardinal {
            while true {
                let event = try await perform(opcode, on: descriptor)
                if let failure = event.result.failure {
                    guard failure.code == .EAGAIN || failure.code == .EWOULDBLOCK else {
                        throw Socket.Error(code: failure.code)
                    }
                    try await ready(descriptor, for: interest)
                    continue
                }
                guard let value = event.result.value else {
                    preconditionFailure("a completion without a failure carries a value")
                }
                return Cardinal(UInt(value))
            }
        }
    }

    extension POSIX.Kernel.Completion.Actor {

        internal func write(
            to handle: borrowing Socket.Handle,
            from bytes: Span<Byte>
        ) async throws(Socket.Error) -> Cardinal {
            let base = bytes.withUnsafeBufferPointer { buffer in buffer.baseAddress }
            guard let base = unsafe base else { return 0 }
            let address = unsafe Memory.Address(base)
            // SAFETY: the caller lends the bytes for the whole call, and the call returns only once the kernel completed the send.
            return try await transfer(
                .send(address: address, length: Memory.Address.Count(UInt(bytes.count))),
                on: handle.descriptor,
                waiting: .write
            )
        }

        internal func write(
            to handle: borrowing Socket.Handle,
            from lease: inout POSIX.Kernel.Lease,
            threshold: Memory.Address.Count
        ) async throws(Socket.Error) -> Cardinal {
            guard Memory.Address.Count(UInt(lease.count)) >= threshold else {
                return try await write(to: handle, from: lease.span)
            }
            while true {
                let event: POSIX.Kernel.Completion.Event
                do throws(POSIX.Kernel.Completion.Failure) {
                    event = try await send(&lease, on: handle.descriptor)
                } catch {
                    throw Socket.Error(error)
                }
                if let failure = event.result.failure {
                    guard failure.code == .EAGAIN || failure.code == .EWOULDBLOCK else {
                        throw Socket.Error(code: failure.code)
                    }
                    try await ready(handle.descriptor, for: .write)
                    continue
                }
                guard let value = event.result.value else {
                    preconditionFailure("a completion without a failure carries a value")
                }
                return Cardinal(UInt(value))
            }
        }

        internal func connect(
            _ handle: borrowing Socket.Handle,
            to address: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length
        ) async throws(Socket.Error) {
            try await Socket.TCP.Connection.connect(
                handle,
                to: address,
                length: length,
                ready: { handle, interest throws(Socket.Error) in
                    try await self.ready(handle.descriptor, for: interest)
                }
            )
        }

        internal func send(
            on handle: borrowing Socket.Handle,
            from bytes: Span<Byte>,
            to address: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length
        ) async throws(Socket.Error) -> Cardinal {
            while true {
                do throws(POSIX.Kernel.Socket.Error) {
                    return try POSIX.Kernel.Socket.Send.to(
                        handle.descriptor,
                        from: bytes,
                        address: address,
                        addressLength: length
                    )
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    try await ready(handle.descriptor, for: .write)
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func receive(
            on handle: borrowing Socket.Handle,
            into output: inout Span<Byte>.Output
        ) async throws(Socket.Error) -> (
            count: Cardinal,
            peer: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length
        ) {
            while true {
                do throws(POSIX.Kernel.Socket.Error) {
                    let result = try POSIX.Kernel.Socket.Receive.from(handle.descriptor, into: &output)
                    return (count: result.count, peer: result.address, length: result.addressLength)
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    try await ready(handle.descriptor, for: .read)
                } catch {
                    throw Socket.Error(error)
                }
            }
        }
    }

    extension POSIX.Kernel.Completion.Actor {

        private static let noBuffers: Error::Error.Code = .posix(105)

        private func series(
            _ current: Series?,
            _ opcode: POSIX.Kernel.Completion.Submission.Opcode,
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            group: POSIX.Kernel.Completion.Buffer.Group = .none,
            flags: POSIX.Kernel.Completion.Submission.Options = []
        ) throws(Socket.Error) -> Series {
            if let current, !current.isFinished { return current }
            do throws(POSIX.Kernel.Completion.Failure) {
                return try start(opcode, on: descriptor, group: group, flags: flags)
            } catch {
                throw Socket.Error(error)
            }
        }

        private func event(of series: Series) async throws(Socket.Error) -> POSIX.Kernel.Completion.Event? {
            while true {
                do throws(POSIX.Kernel.Completion.Failure) {
                    return try await next(series)
                } catch .cancelled where !Task.isCancelled {
                    return nil
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func accept(
            on handle: borrowing Socket.Handle
        ) async throws(Socket.Error) -> Socket.Accepted {
            guard let state = handle.completion else { throw .registration(.missing) }
            while true {
                let series = try series(state.accept, .accept, on: handle.descriptor)
                state.accept = series
                guard let event = try await event(of: series) else { continue }
                if let failure = event.result.failure {
                    throw Socket.Error(code: failure.code)
                }
                guard let value = event.result.value else {
                    preconditionFailure("a completion without a failure carries a value")
                }
                let descriptor = POSIX.Kernel.Descriptor(_rawValue: value)
                let peer: POSIX.Kernel.Socket.Address.Storage
                do throws(POSIX.Kernel.Socket.Error) {
                    peer = try POSIX.Kernel.Socket.Name.peer(descriptor).address
                } catch {
                    Socket.Event.close(consume descriptor)
                    throw Socket.Error(error)
                }
                try Socket.Event.prepare(descriptor)
                return Socket.Accepted(descriptor: consume descriptor, peer: peer)
            }
        }

        internal func lease(
            from handle: borrowing Socket.Handle,
            group: POSIX.Kernel.Completion.Buffer.Group
        ) async throws(Socket.Error) -> POSIX.Kernel.Lease? {
            guard let state = handle.completion else { throw .registration(.missing) }
            var restarted = false
            while true {
                let series = try series(
                    state.receive,
                    .receive(address: 0, length: 0),
                    on: handle.descriptor,
                    group: group,
                    flags: .bufferSelect
                )
                state.receive = series
                guard let event = try await event(of: series) else { continue }
                if let failure = event.result.failure {
                    if failure.code == Self.noBuffers && !restarted {
                        restarted = true
                        continue
                    }
                    throw Socket.Error(code: failure.code)
                }
                guard event.result.value != 0 else { return nil }
                do throws(POSIX.Kernel.Lease.Error) {
                    return try lease(event)
                } catch {
                    throw .platform(.ENOMEM)
                }
            }
        }

        internal func read(
            from handle: borrowing Socket.Handle,
            into output: inout Span<Byte>.Output,
            group: POSIX.Kernel.Completion.Buffer.Group
        ) async throws(Socket.Error) -> Cardinal {
            guard let state = handle.completion else { throw .registration(.missing) }
            if state.rest == nil {
                guard let lease = try await lease(from: handle, group: group) else { return 0 }
                state.rest = consume lease
                state.offset = 0
            }
            guard let lease = state.rest.take() else { return 0 }
            let offset = state.offset
            let count = Self.copy(lease, from: offset, into: &output)
            if offset + count < lease.count {
                state.offset = offset + count
                state.rest = consume lease
            }
            return Cardinal(UInt(count))
        }

        private static func copy(
            _ lease: borrowing POSIX.Kernel.Lease,
            from offset: Int,
            into output: inout Span<Byte>.Output
        ) -> Int {
            let available = lease.count - offset
            let span = lease.span
            return unsafe output.withUnsafeMutableBufferPointer {
                (buffer: UnsafeMutableBufferPointer<Byte>, initialized: inout Int) -> Int in
                let count = min(buffer.count - initialized, available)
                guard count > 0, let target = buffer.baseAddress else { return 0 }
                span.withUnsafeBufferPointer { source in
                    guard let origin = source.baseAddress else { return }
                    // SAFETY: both ranges hold `count` bytes: the output's free space and the lease's bytes after `offset`.
                    unsafe target.advanced(by: initialized).update(
                        from: origin.advanced(by: offset),
                        count: count
                    )
                }
                initialized += count
                return count
            }
        }
    }
#endif
