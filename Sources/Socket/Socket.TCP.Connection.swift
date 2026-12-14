public import IO
public import Kernel
public import Span

extension Socket.TCP {

    public struct Connection: ~Copyable, Sendable {

        public let descriptor: POSIX.Kernel.Descriptor

        public let peer: POSIX.Kernel.Socket.Address.Storage

        public let io: IO<Socket.Capabilities>

        internal init(
            descriptor: consuming POSIX.Kernel.Descriptor,
            peer: POSIX.Kernel.Socket.Address.Storage,
            io: IO<Socket.Capabilities>
        ) {
            self.descriptor = descriptor
            self.peer = peer
            self.io = io
        }
    }
}

extension Socket.TCP.Connection {

    public borrowing func read(
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> Cardinal {
        try await io.read(from: descriptor, into: &output)
    }

    public borrowing func write(
        from bytes: Span<Byte>
    ) async throws(Socket.Error) -> Cardinal {
        try await io.write(to: descriptor, from: bytes)
    }

    public consuming func close() async {
        await io.close(consume descriptor)
    }
}

extension Socket.TCP.Connection {

    public borrowing func shutdown(
        how: POSIX.Kernel.Socket.Shutdown.How
    ) throws(Socket.Error) {
        do throws(POSIX.Kernel.Socket.Shutdown.Error) {
            try POSIX.Kernel.Socket.Shutdown.shutdown(descriptor, how: how)
        } catch {
            switch error {
            case .platform(let err): throw .platform(err.code)
            }
        }
    }
}

extension Socket.TCP.Connection {

    public static func connect(
        to address: POSIX.Kernel.Socket.Address.IPv4,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> sending Socket.TCP.Connection {
        let socket: POSIX.Kernel.Descriptor
        do throws(POSIX.Kernel.Socket.Error) {
            socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
        } catch {
            throw Socket.Error(error)
        }
        try Socket.Event.prepare(socket)
        try await io.connect(socket, to: address.storage, length: POSIX.Kernel.Socket.Address.IPv4.size)
        return Socket.TCP.Connection(descriptor: consume socket, peer: address.storage, io: io)
    }

    public static func connect(
        to address: POSIX.Kernel.Socket.Address.IPv6,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> sending Socket.TCP.Connection {
        let socket: POSIX.Kernel.Descriptor
        do throws(POSIX.Kernel.Socket.Error) {
            socket = try POSIX.Kernel.Socket.Create.create(domain: .inet6, kind: .stream)
        } catch {
            throw Socket.Error(error)
        }
        try Socket.Event.prepare(socket)
        try await io.connect(socket, to: address.storage, length: POSIX.Kernel.Socket.Address.IPv6.size)
        return Socket.TCP.Connection(descriptor: consume socket, peer: address.storage, io: io)
    }
}

extension Socket.TCP.Connection {

    package static func connect(
        _ descriptor: borrowing POSIX.Kernel.Descriptor,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length,
        ready: (borrowing POSIX.Kernel.Descriptor, POSIX.Kernel.Event.Interest) async throws(Socket.Error) ->
            Void
    ) async throws(Socket.Error) {

        do throws(POSIX.Kernel.Socket.Error) {
            try ISO.`9945`.Kernel.Socket.Connect.connect(descriptor, address: address, length: length)
            return
        } catch {
            let code = error.code
            guard code.isInterrupted || code.isInProgress else {
                throw Socket.Error(error)
            }
        }

        try await ready(descriptor, .write)

        let pending: Error::Error.Code
        do throws(POSIX.Kernel.Socket.Error) {
            pending = try ISO.`9945`.Kernel.Socket.getError(descriptor)
        } catch {
            throw Socket.Error(error)
        }
        guard pending == .posix(0) else {
            throw .platform(pending)
        }
    }

}
