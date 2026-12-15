public import IO
public import Kernel
public import Span
public import Thread_Event

extension Socket.TCP {

    public struct Connection: ~Copyable, Sendable {

        public let handle: Socket.Handle

        public let peer: POSIX.Kernel.Socket.Address.Storage

        public let io: IO<Socket.Capabilities>

        internal init(
            handle: consuming Socket.Handle,
            peer: POSIX.Kernel.Socket.Address.Storage,
            io: IO<Socket.Capabilities>
        ) {
            self.handle = handle
            self.peer = peer
            self.io = io
        }
    }
}

extension Socket.TCP.Connection {

    public borrowing func read(
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> Cardinal {
        try await io.read(from: handle, into: &output)
    }

    public borrowing func write(
        from bytes: Span<Byte>
    ) async throws(Socket.Error) -> Cardinal {
        try await io.write(to: handle, from: bytes)
    }

    public borrowing func write(
        from lease: inout POSIX.Kernel.Lease
    ) async throws(Socket.Error) -> Cardinal {
        try await io.write(to: handle, from: &lease)
    }

    public borrowing func receive() async throws(Socket.Error) -> POSIX.Kernel.Lease? {
        try await io.lease(from: handle)
    }

    public consuming func close() async {
        await io.close(consume handle)
    }
}

extension Socket.TCP.Connection {

    public borrowing func shutdown(
        how: POSIX.Kernel.Socket.Shutdown.How
    ) throws(Socket.Error) {
        do throws(POSIX.Kernel.Socket.Shutdown.Error) {
            try POSIX.Kernel.Socket.Shutdown.shutdown(handle.descriptor, how: how)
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
        return try await connect(
            try await io.open(consume socket),
            to: address.storage,
            length: POSIX.Kernel.Socket.Address.IPv4.size,
            io: io
        )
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
        return try await connect(
            try await io.open(consume socket),
            to: address.storage,
            length: POSIX.Kernel.Socket.Address.IPv6.size,
            io: io
        )
    }
}

extension Socket.TCP.Connection {

    private static func connect(
        _ handle: consuming Socket.Handle,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> sending Socket.TCP.Connection {
        do throws(Socket.Error) {
            try await io.connect(handle, to: address, length: length)
        } catch {
            await io.close(consume handle)
            throw error
        }
        return Socket.TCP.Connection(handle: consume handle, peer: address, io: io)
    }
}

extension Socket.TCP.Connection {

    package static func connect(
        _ handle: borrowing Socket.Handle,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length,
        ready: (borrowing Socket.Handle, POSIX.Kernel.Event.Interest) async throws(Socket.Error) -> Void
    ) async throws(Socket.Error) {

        do throws(POSIX.Kernel.Socket.Error) {
            try ISO.`9945`.Kernel.Socket.Connect.connect(handle.descriptor, address: address, length: length)
            return
        } catch {
            let code = error.code
            guard code.isInterrupted || code.isInProgress else {
                throw Socket.Error(error)
            }
        }

        try await ready(handle, .write)

        let pending: Error::Error.Code
        do throws(POSIX.Kernel.Socket.Error) {
            pending = try ISO.`9945`.Kernel.Socket.getError(handle.descriptor)
        } catch {
            throw Socket.Error(error)
        }
        guard pending == .posix(0) else {
            throw .platform(pending)
        }
    }

}

extension Socket.TCP.Connection {

    public mutating func split<Read: Sendable, Write: Sendable, Failure: Swift.Error>(
        reading: @Sendable (borrowing Socket.Reader) async throws(Failure) -> Read,
        writing: @Sendable (borrowing Socket.Writer) async throws(Failure) -> Write
    ) async throws(Failure) -> (read: Read, write: Write) {
        let connection = consume self
        var handle = connection.handle
        let (read, write) = await Socket.Split.run(
            &handle,
            capabilities: connection.io.capabilities,
            reading: reading,
            writing: writing
        )
        self = Socket.TCP.Connection(handle: handle, peer: connection.peer, io: connection.io)
        return (try read.get(), try write.get())
    }
}
