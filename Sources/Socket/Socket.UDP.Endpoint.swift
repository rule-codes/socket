public import IO
public import Kernel
public import Span

extension Socket.UDP {

    public struct Endpoint: ~Copyable, Sendable {

        public let handle: Socket.Handle

        public let io: IO<Socket.Capabilities>

        internal init(
            handle: consuming Socket.Handle,
            io: IO<Socket.Capabilities>
        ) {
            self.handle = handle
            self.io = io
        }
    }
}

extension Socket.UDP.Endpoint {

    public static func bound(
        to address: POSIX.Kernel.Socket.Address.IPv4,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> Socket.UDP.Endpoint {
        let fd = try createBind(address: address)
        try Socket.Event.prepare(fd)
        return Socket.UDP.Endpoint(handle: try await io.open(consume fd), io: io)
    }

    public static func bound(
        to address: POSIX.Kernel.Socket.Address.IPv6,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> Socket.UDP.Endpoint {
        let fd = try createBind(address: address)
        try Socket.Event.prepare(fd)
        return Socket.UDP.Endpoint(handle: try await io.open(consume fd), io: io)
    }

    private static func createBind(
        address: POSIX.Kernel.Socket.Address.IPv4
    ) throws(Socket.Error) -> POSIX.Kernel.Descriptor {
        do throws(POSIX.Kernel.Socket.Error) {
            let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .datagram)
            try POSIX.Kernel.Socket.Bind.bind(socket, address: address)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }

    private static func createBind(
        address: POSIX.Kernel.Socket.Address.IPv6
    ) throws(Socket.Error) -> POSIX.Kernel.Descriptor {
        do throws(POSIX.Kernel.Socket.Error) {
            let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet6, kind: .datagram)
            try POSIX.Kernel.Socket.Bind.bind(socket, address: address)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }
}

extension Socket.UDP.Endpoint {

    public borrowing func send(
        _ bytes: Span<Byte>,
        to peer: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) -> Cardinal {
        try await io.send(on: handle, from: bytes, to: peer, length: length)
    }

    public borrowing func send(
        _ bytes: Span<Byte>,
        to address: POSIX.Kernel.Socket.Address.IPv4
    ) async throws(Socket.Error) -> Cardinal {
        try await send(bytes, to: address.storage, length: POSIX.Kernel.Socket.Address.IPv4.size)
    }

    public borrowing func send(
        _ bytes: Span<Byte>,
        to address: POSIX.Kernel.Socket.Address.IPv6
    ) async throws(Socket.Error) -> Cardinal {
        try await send(bytes, to: address.storage, length: POSIX.Kernel.Socket.Address.IPv6.size)
    }

    public borrowing func receive(
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> (
        count: Cardinal, peer: POSIX.Kernel.Socket.Address.Storage, length: POSIX.Kernel.Socket.Address.Length
    ) {
        try await io.receive(on: handle, into: &output)
    }

    public consuming func close() async {
        await io.close(consume handle)
    }
}

extension Socket.UDP.Endpoint {

    public borrowing func port() throws(Socket.Error) -> UInt16 {
        let storage: POSIX.Kernel.Socket.Address.Storage
        do throws(POSIX.Kernel.Socket.Error) {
            storage = try POSIX.Kernel.Socket.Name.local(handle.descriptor).address
        } catch {
            throw .platform(error.code)
        }
        return storage._port
    }
}

extension Socket.UDP.Endpoint {

    public consuming func connect(
        to address: POSIX.Kernel.Socket.Address.IPv4
    ) async throws(Socket.Error) -> Socket.UDP.Connection {
        try await connect(to: address.storage, length: POSIX.Kernel.Socket.Address.IPv4.size)
    }

    public consuming func connect(
        to address: POSIX.Kernel.Socket.Address.IPv6
    ) async throws(Socket.Error) -> Socket.UDP.Connection {
        try await connect(to: address.storage, length: POSIX.Kernel.Socket.Address.IPv6.size)
    }

    private consuming func connect(
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) -> Socket.UDP.Connection {
        let endpoint = consume self
        do throws(Socket.Error) {
            try await endpoint.io.connect(endpoint.handle, to: address, length: length)
        } catch {
            await endpoint.io.close(endpoint.handle)
            throw error
        }
        return Socket.UDP.Connection(handle: endpoint.handle, peer: address, io: endpoint.io)
    }
}
