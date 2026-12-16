#if !os(Windows)
    public import IO
    public import Iterator
    public import Kernel
    import Kernel_Event

    extension Socket {

        public struct Listener: ~Copyable, Sendable {
            let handle: Handle
            let io: IO<Capabilities>

            public init(
                on address: Address,
                backlog: Kernel.Socket.Backlog = .max,
                io: IO<Capabilities>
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
                self.handle = try await io.capabilities.open(descriptor, .read)
                self.io = io
            }
        }
    }

    extension Socket.Listener: Iterator.Async.`Protocol` {

        public func next() async throws(Socket.Failure) -> sending Socket.Accepted? {
            try await accept()
        }

        public func accept() async throws(Socket.Failure) -> sending Socket.Accepted {
            try await accept(io: io)
        }

        public func accept(io other: IO<Socket.Capabilities>) async throws(Socket.Failure) -> sending Socket.Accepted {
            while true {
                let accepted = try await io.capabilities.accept(handle)
                let peer = Socket.Address(accepted.address)
                let descriptor = accepted.descriptor
                do throws(Kernel.Socket.Error) {
                    try Socket.prepare(descriptor, peer?.family)
                } catch {
                    continue
                }
                let connection = try await other.capabilities.open(descriptor, [.read, .write])
                return Socket.Accepted(connection: Socket.Connection(connection, io: other), peer: peer)
            }
        }

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try io.capabilities.address(handle) }
        }

        public consuming func close() async {
            let (last, io) = (handle, io)
            _ = consume self
            await io.capabilities.close(last)
        }
    }
#endif
