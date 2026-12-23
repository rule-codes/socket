#if !os(Windows)
    public import Byte
    public import IO
    import Kernel
    import Kernel_Event

    extension Socket {

        public struct Endpoint: ~Copyable, Sendable {
            let handle: Handle
            let io: IO<Capabilities>

            public init(on address: Address, io: IO<Capabilities>) async throws(Failure) {
                let descriptor = try Socket.open(address.family, .datagram)
                do throws(Kernel.Socket.Error) {
                    try Kernel.Socket.Bind.bind(descriptor, address: address.storage, length: address.length)
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
                self.handle = try await io.capabilities.open(descriptor, [.read, .write])
                self.io = io
            }

            public init(to peer: Address, io: IO<Capabilities>) async throws(Failure) {
                let handle = try await io.capabilities.open(Socket.open(peer.family, .datagram), [.read, .write])
                try await io.capabilities.connect(handle, peer)
                self.handle = handle
                self.io = io
            }
        }
    }

    extension Socket.Endpoint {

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try io.capabilities.address(handle) }
        }

        public var peer: Socket.Address? {
            get throws(Socket.Failure) { try io.capabilities.peer(handle) }
        }

        public func send(_ bytes: Span<Byte>, to address: Socket.Address) async throws(Socket.Failure) {
            _ = try await io.capabilities.send(handle, bytes, address)
        }

        public func send(_ bytes: Span<Byte>) async throws(Socket.Failure) {
            _ = try await io.capabilities.write(handle, bytes)
        }

        public func receive(into output: inout OutputSpan<Byte>) async throws(Socket.Failure) -> Socket.Datagram {
            precondition(!output.isFull, "a datagram needs free capacity")
            return try await io.capabilities.receive(handle, &output)
        }

        public consuming func close() async {
            let (last, io) = (handle, io)
            _ = consume self
            await io.capabilities.close(last)
        }
    }
#endif
