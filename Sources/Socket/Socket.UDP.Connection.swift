public import IO
public import Kernel
public import Span

extension Socket.UDP {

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

extension Socket.UDP.Connection {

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

    public consuming func close() async {
        await io.close(consume handle)
    }
}

extension Socket.UDP.Connection {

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
        self = Socket.UDP.Connection(handle: handle, peer: connection.peer, io: connection.io)
        return (try read.get(), try write.get())
    }
}
