public import IO_Kernel
public import Kernel
public import Span

extension IO where Capabilities == Sockets.Capabilities {

    @inlinable
    public func prepare(
        _ fd: borrowing Kernel::Kernel.Descriptor
    ) throws(Sockets.Error) {
        try capabilities.prepare(fd)
    }

    @inlinable
    public func read(
        from fd: borrowing Kernel::Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Sockets.Error) -> Int {
        try await capabilities.read(fd, &output)
    }

    @inlinable
    public func write(
        to fd: borrowing Kernel::Kernel.Descriptor,
        from bytes: Span<Byte>
    ) async throws(Sockets.Error) -> Int {
        try await capabilities.write(fd, bytes)
    }

    @inlinable
    public func close(_ fd: consuming Kernel::Kernel.Descriptor) async {
        await capabilities.close(consume fd)
    }

    @inlinable
    public func ready(
        from fd: borrowing Kernel::Kernel.Descriptor,
        interest: Kernel::Kernel.Event.Interest
    ) async throws(Sockets.Error) {
        try await capabilities.ready(fd, interest)
    }

    @inlinable
    public func connect(
        _ fd: borrowing Kernel::Kernel.Descriptor,
        to address: Kernel::Kernel.Socket.Address.Storage,
        length: Kernel::Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) {
        try await capabilities.connect(fd, address, length)
    }

    @inlinable
    public func send(
        on fd: borrowing Kernel::Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel::Kernel.Socket.Address.Storage,
        length: Kernel::Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) -> Int {
        try await capabilities.send(fd, bytes, address, length)
    }

    @inlinable
    public func receive(
        on fd: borrowing Kernel::Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Sockets.Error) -> (
        count: Int, peer: Kernel::Kernel.Socket.Address.Storage, length: Kernel::Kernel.Socket.Address.Length
    ) {
        try await capabilities.receive(fd, &output)
    }

    @inlinable
    public var unownedExecutor: UnownedSerialExecutor {
        unsafe runner.executor()
    }
}
