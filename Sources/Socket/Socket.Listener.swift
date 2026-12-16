#if !os(Windows)
    public import Iterator
    public import Kernel
    public import Kernel_Event
    public import Thread_Event

    extension Socket {

        public struct Listener: ~Copyable, Sendable {
            let registration: Kernel.Event.Registration
            let events: Kernel.Event.Actor

            public init(
                on address: Address,
                backlog: Kernel.Socket.Backlog = .max,
                events: Kernel.Event.Actor
            ) async throws(Failure) {
                let descriptor = try Socket.open(address.family, .stream)
                do throws(Kernel.Socket.Error) {
                    if address.family != .unix {
                        try ISO.`9945`.Kernel.Socket.Option.set(
                            descriptor,
                            level: .socket,
                            name: .reuseAddress,
                            to: .enabled
                        )
                    }
                    try Kernel.Socket.Bind.bind(descriptor, address: address.storage, length: address.length)
                    try Kernel.Socket.Listen.listen(descriptor, backlog: backlog)
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
                self.registration = try await events.register(descriptor, for: .read)
                self.events = events
            }
        }
    }

    extension Socket.Listener: Iterator.Async.`Protocol` {

        public func next() async throws(Socket.Failure) -> sending Socket.Accepted? {
            try await accept()
        }

        public func accept() async throws(Socket.Failure) -> sending Socket.Accepted {
            while true {
                let accepted = try await registration.perform(for: .read) {
                    descriptor throws(Socket.Failure) -> ISO.`9945`.Kernel.Socket.Accept.Result? in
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
                let peer = Socket.Address(accepted.address)
                let descriptor = accepted.descriptor
                do throws(Kernel.Socket.Error) {
                    if let peer { try Socket.prepare(descriptor, peer.family) }
                } catch {
                    continue
                }
                let connection = try await events.register(descriptor, for: [.read, .write])
                return Socket.Accepted(connection: Socket.Connection(connection), peer: peer)
            }
        }

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try Socket.local(registration.descriptor) }
        }

        public consuming func close() async {
            let last = registration
            _ = consume self
            await Kernel.Event.Registration.close(last)
        }
    }
#endif
