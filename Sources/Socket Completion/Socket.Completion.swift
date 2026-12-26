#if Completion && (os(Linux) || os(Windows))
    import Byte
    import Cardinal
    import Kernel
    import Kernel_Completion
    import Kernel_Event
    import Memory
    import Socket
    import Thread_Completion
    import Thread_Lease

    extension Socket {

        // SAFETY: on Linux the actor's thread alone touches `accepting` while a listener is open, and `receiving`, `rest` and `offset` while a reader is; the close, the end or the deinit that takes them comes after the last call that used them. On Windows nothing in it changes.
        final class Completion: @unchecked Sendable {
            let descriptor: Kernel.Socket.Descriptor
            let actor: Kernel.Completion.Actor
            #if os(Windows)
                let kind: Kernel.Socket.Kind
            #else
                var accepting: Kernel.Completion.Actor.Series?
                var receiving: Kernel.Completion.Actor.Series?
                var rest: Kernel.Lease?
                var offset = 0
            #endif

            init(_ descriptor: consuming Kernel.Socket.Descriptor, actor: Kernel.Completion.Actor) throws(Failure) {
                guard !actor.isShutdown else { throw .left(.shutdown) }
                try Attempt.prepare(descriptor)
                #if os(Windows)
                    do throws(Kernel.Socket.Error) {
                        self.kind = try Microsoft.Windows32.Kernel.Socket.kind(descriptor)
                    } catch {
                        throw .right(.platform(error.code))
                    }
                #endif
                self.descriptor = descriptor
                self.actor = actor
            }

            deinit {
                #if os(Linux)
                    if let accepting { actor.release(accepting) }
                    if let receiving { actor.release(receiving) }
                #endif
            }
        }
    }
#endif

#if Completion && os(Linux)
    extension Socket.Completion: Socket.Waiting {

        func perform<Value: ~Copyable>(
            for interest: Kernel.Event.Interest,
            _ attempt: (borrowing Kernel.Descriptor) throws(Socket.Failure) -> Value?
        ) async throws(Socket.Failure) -> Value {
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard !actor.isShutdown else { throw .left(.shutdown) }
                if let value = try attempt(descriptor) { return value }
                try await actor.wait(for: interest, on: self)
            }
        }

        func end(_ how: Kernel.Socket.Shutdown.How) {
            if how == .read {
                if let series = receiving.take() { actor.release(series) }
                rest = nil
            }
            Socket.Attempt.end(descriptor, how)
        }

        static func close(_ socket: consuming Socket.Completion) async {
            let (actor, series) = (socket.actor, socket.accepting)
            _ = consume socket
            if let series { await actor.abandon(series) }
        }
    }
#endif

#if Completion && os(Windows)
    extension Socket.Completion {

        func attach(_ incoming: Incoming) async throws(Socket.Failure) {
            let isAttached = incoming.remove(descriptor)
            do throws(Kernel.Completion.Error) {
                try await actor.attach(descriptor)
            } catch {
                guard isAttached, error == .platform(.ERROR_INVALID_PARAMETER) else { throw Socket.Failure(error) }
            }
        }

        private func submit(
            _ opcode: Kernel.Completion.Submission.Opcode
        ) async throws(Socket.Failure) -> Kernel.Completion.Event {
            do throws(Kernel.Completion.Failure) {
                return try await actor.submit(opcode, on: descriptor) { event throws(Kernel.Completion.Failure) in
                    if let error = event.result.failure { throw Kernel.Completion.Failure(error) }
                    return event
                }
            } catch {
                throw Socket.Failure(error)
            }
        }
    }

    extension Socket.Completion: Socket.Waiting {

        func perform<Value: ~Copyable>(
            for interest: Socket.Interest,
            _ attempt: (borrowing Kernel.Socket.Descriptor) throws(Socket.Failure) -> Value?
        ) async throws(Socket.Failure) -> Value {
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard !actor.isShutdown else { throw .left(.shutdown) }
                if let value = try attempt(descriptor) { return value }
                if interest.contains(.read) {
                    try await arrival()
                } else {
                    try await turn()
                }
            }
        }

        private func turn() async throws(Socket.Failure) {
            do throws(Kernel.Completion.Failure) {
                try await actor.submit(.noOperation) { _ in }
            } catch {
                throw Socket.Failure(error)
            }
        }

        // SOURCE: libuv, src/win/udp.c: a receive of no bytes ends when some have come and takes none; of a datagram it must peek, or it takes the whole.
        private func arrival() async throws(Socket.Failure) {
            let room = Room(count: 1)
            defer { withExtendedLifetime(room) {} }
            do throws(Socket.Failure) {
                _ = try await submit(.receive(address: room.address, length: 0, flags: kind == .stream ? .none : .peek))
            } catch .right(.platform(.WSAEMSGSIZE)) {
            } catch .right(.platform(.WSAECONNRESET)) {
            } catch .right(.platform(.WSAECONNABORTED)) {
            }
        }
    }

    extension Socket.Completion {

        func accept(_ incoming: Incoming) async throws(Socket.Failure) -> Socket.Accept.Result {
            guard let family = try Socket.Attempt.address(descriptor)?.family else { throw .right(.invalidDescriptor) }
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                let event: Kernel.Completion.Event
                do throws(Socket.Failure) {
                    event = try await submit(.accept(family: family))
                } catch .right(.platform(.WSAECONNRESET)) {
                    continue
                }
                guard let accepted = await actor.accepted(event.token) else {
                    preconditionFailure("an accept that succeeded has its socket")
                }
                do throws(Kernel.Socket.Error) {
                    let peer = try Kernel.Socket.Name.peer(accepted)
                    incoming.insert(accepted)
                    return Socket.Accept.Result(descriptor: accepted, address: peer)
                } catch {
                    continue
                }
            }
        }

        func connect(to address: Socket.Address) async throws(Socket.Failure) {
            guard !Task.isCancelled else { throw .left(.cancelled) }
            guard kind == .stream else {
                var started = false
                _ = try Socket.Attempt.connect(descriptor, to: address, started: &started)
                return
            }
            // SOURCE: Microsoft Win32 API, mswsock.h, ConnectEx: the socket is bound first.
            do throws(Kernel.Socket.Error) {
                let own: Kernel.Socket.Address.Storage =
                    switch address {
                    case .ipv4: Kernel.Socket.Address.IPv4.any(port: 0).storage
                    case .ipv6: Kernel.Socket.Address.IPv6.any(port: 0).storage
                    }
                try Kernel.Socket.bind(descriptor, address: own)
            } catch {
                throw .right(.platform(error.code))
            }
            _ = try await submit(.connect(address: address.storage))
        }

        // SAFETY: a send that is cancelled resets its connection, so one that waits owns its bytes and goes on after its writer was cancelled.
        func write(_ bytes: Span<Byte>) async throws(Socket.Failure) -> Cardinal {
            guard !Task.isCancelled else { throw .left(.cancelled) }
            guard !actor.isShutdown else { throw .left(.shutdown) }
            if let count = try Socket.Attempt.write(descriptor, bytes) { return count }
            let room = Room(bytes.extracting(first: Socket.Attempt.piece))
            let (end, ending) = AsyncStream<Never>.makeStream()
            let sending = Task { () async -> Result<Cardinal, Socket.Failure> in
                defer {
                    withExtendedLifetime(room) {}
                    ending.finish()
                }
                do throws(Socket.Failure) {
                    let event = try await submit(.send(address: room.address, length: room.count))
                    return .success(Cardinal(UInt(event.result.value ?? 0)))
                } catch .right(.platform(.WSAECONNABORTED)) {
                    return .failure(.right(.writeClosed))
                } catch {
                    return .failure(error)
                }
            }
            for await _ in end {}
            guard !Task.isCancelled else { throw .left(.cancelled) }
            return try await sending.value.get()
        }
    }
#endif
