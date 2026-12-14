public import IO
public import Kernel
public import Span

extension IO where Capabilities == Socket.Capabilities {

    @inlinable
    public func read(
        from fd: borrowing POSIX.Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.read(fd, &output)
    }

    @inlinable
    public func write(
        to fd: borrowing POSIX.Kernel.Descriptor,
        from bytes: Span<Byte>
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.write(fd, bytes)
    }

    @inlinable
    public func close(_ fd: consuming POSIX.Kernel.Descriptor) async {
        await capabilities.close(consume fd)
    }

    @inlinable
    public func accept(
        on fd: borrowing POSIX.Kernel.Descriptor
    ) async throws(Socket.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result {
        try await capabilities.accept(fd)
    }

    @inlinable
    public func connect(
        _ fd: borrowing POSIX.Kernel.Descriptor,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) {
        try await capabilities.connect(fd, address, length)
    }

    @inlinable
    public func send(
        on fd: borrowing POSIX.Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.send(fd, bytes, address, length)
    }

    @inlinable
    public func receive(
        on fd: borrowing POSIX.Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> (
        count: Cardinal, peer: POSIX.Kernel.Socket.Address.Storage, length: POSIX.Kernel.Socket.Address.Length
    ) {
        try await capabilities.receive(fd, &output)
    }
}
