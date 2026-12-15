public import IO
public import Kernel
public import Span
public import Thread_Event

extension Socket.Unix {

    public struct Connection: ~Copyable, Sendable {

        public let handle: Socket.Handle

        public let peer: Kernel.Socket.Address.Storage

        public let io: IO<Socket.Capabilities>

        internal init(
            handle: consuming Socket.Handle,
            peer: Kernel.Socket.Address.Storage,
            io: IO<Socket.Capabilities>
        ) {
            self.handle = handle
            self.peer = peer
            self.io = io
        }
    }
}

extension Socket.Unix.Connection {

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
        from lease: inout Kernel.Lease
    ) async throws(Socket.Error) -> Cardinal {
        try await io.write(to: handle, from: &lease)
    }

    public borrowing func receive() async throws(Socket.Error) -> Kernel.Lease? {
        try await io.lease(from: handle)
    }

    public consuming func close() async {
        await io.close(consume handle)
    }
}

extension Socket.Unix.Connection {

    public borrowing func shutdown(
        how: Kernel.Socket.Shutdown.How
    ) throws(Socket.Error) {
        do throws(Kernel.Socket.Shutdown.Error) {
            try Kernel.Socket.Shutdown.shutdown(handle.descriptor, how: how)
        } catch {
            switch error {
            case .platform(let err): throw .platform(err.code)
            }
        }
    }
}

extension Socket.Unix.Connection {

    public static func connect(
        to address: Kernel.Socket.Address.Unix,
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> sending Socket.Unix.Connection {
        let socket: Kernel.Descriptor
        do throws(Kernel.Socket.Error) {
            socket = try Kernel.Socket.Create.create(domain: .unix, kind: .stream)
        } catch {
            throw Socket.Error(error)
        }
        try Socket.Event.prepare(socket)
        let handle = try await io.open(consume socket)
        let peer = address.storage
        do throws(Socket.Error) {
            try await io.connect(handle, to: peer, length: address.length)
        } catch {
            await io.close(consume handle)
            throw error
        }
        return Socket.Unix.Connection(handle: consume handle, peer: peer, io: io)
    }
}

extension Socket.Unix.Connection {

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
        self = Socket.Unix.Connection(handle: handle, peer: connection.peer, io: connection.io)
        return (try read.get(), try write.get())
    }
}
