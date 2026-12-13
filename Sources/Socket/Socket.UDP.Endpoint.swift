public import Kernel
public import Span
public import Thread_Event

extension Socket.UDP {

    public struct Endpoint: ~Copyable, Sendable {

        public let descriptor: Kernel.Descriptor

        public let io: IO<Socket.Capabilities>

        internal init(
            descriptor: consuming Kernel.Descriptor,
            io: IO<Socket.Capabilities>
        ) {
            self.descriptor = descriptor
            self.io = io
        }
    }
}

extension Socket.UDP.Endpoint {

    public static func bound(
        to address: Kernel.Socket.Address.IPv4,
        io: IO<Socket.Capabilities>
    ) throws(Socket.Error) -> Socket.UDP.Endpoint {
        let fd = try createBind(address: address)
        try Socket.Event.prepare(fd)
        return Socket.UDP.Endpoint(descriptor: consume fd, io: io)
    }

    public static func bound(
        to address: Kernel.Socket.Address.IPv6,
        io: IO<Socket.Capabilities>
    ) throws(Socket.Error) -> Socket.UDP.Endpoint {
        let fd = try createBind(address: address)
        try Socket.Event.prepare(fd)
        return Socket.UDP.Endpoint(descriptor: consume fd, io: io)
    }

    private static func createBind(
        address: Kernel.Socket.Address.IPv4
    ) throws(Socket.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .inet, kind: .datagram)
            try Kernel.Socket.Bind.bind(socket, address: address)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }

    private static func createBind(
        address: Kernel.Socket.Address.IPv6
    ) throws(Socket.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .inet6, kind: .datagram)
            try Kernel.Socket.Bind.bind(socket, address: address)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }
}

extension Socket.UDP.Endpoint {

    public borrowing func send(
        _ bytes: Span<Byte>,
        to peer: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) async throws(Socket.Error) -> Cardinal {
        try await io.send(on: descriptor, from: bytes, to: peer, length: length)
    }

    public borrowing func send(
        _ bytes: Span<Byte>,
        to address: Kernel.Socket.Address.IPv4
    ) async throws(Socket.Error) -> Cardinal {
        try await send(bytes, to: address.storage, length: Kernel.Socket.Address.IPv4.size)
    }

    public borrowing func send(
        _ bytes: Span<Byte>,
        to address: Kernel.Socket.Address.IPv6
    ) async throws(Socket.Error) -> Cardinal {
        try await send(bytes, to: address.storage, length: Kernel.Socket.Address.IPv6.size)
    }

    public borrowing func receive(
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> (
        count: Cardinal, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        try await io.receive(on: descriptor, into: &output)
    }

    public consuming func close() async {
        await io.close(consume descriptor)
    }
}

extension Socket.UDP.Endpoint {

    public borrowing func port() throws(Socket.Error) -> UInt16 {
        let storage: Kernel.Socket.Address.Storage
        do throws(Kernel.Socket.Error) {
            storage = try Kernel.Socket.Name.local(descriptor).address
        } catch {
            throw .platform(error.code)
        }
        return storage._port
    }
}
