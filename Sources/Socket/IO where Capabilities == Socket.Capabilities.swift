public import IO
public import Kernel
public import Span
public import Thread_Event

extension IO where Capabilities == Socket.Capabilities {

    @inlinable
    public func open(
        _ fd: consuming POSIX.Kernel.Descriptor
    ) async throws(Socket.Error) -> Socket.Handle {
        try await capabilities.open(consume fd)
    }

    @inlinable
    public func read(
        from handle: borrowing Socket.Handle,
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.read(handle, &output)
    }

    @inlinable
    public func write(
        to handle: borrowing Socket.Handle,
        from bytes: Span<Byte>
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.write(handle, bytes)
    }

    @inlinable
    public func write(
        to handle: borrowing Socket.Handle,
        from lease: inout POSIX.Kernel.Lease
    ) async throws(Socket.Error) -> Cardinal {
        guard let lend = capabilities.lend else {
            return try await capabilities.write(handle, lease.span)
        }
        return try await lend(handle, &lease)
    }

    @inlinable
    public func close(_ handle: consuming Socket.Handle) async {
        await capabilities.close(consume handle)
    }

    @inlinable
    public func accept(
        on handle: borrowing Socket.Handle
    ) async throws(Socket.Error) -> Socket.Accepted {
        try await capabilities.accept(handle)
    }

    @inlinable
    public func connect(
        _ handle: borrowing Socket.Handle,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) {
        try await capabilities.connect(handle, address, length)
    }

    @inlinable
    public func send(
        on handle: borrowing Socket.Handle,
        from bytes: Span<Byte>,
        to address: POSIX.Kernel.Socket.Address.Storage,
        length: POSIX.Kernel.Socket.Address.Length
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.send(handle, bytes, address, length)
    }

    @inlinable
    public func receive(
        on handle: borrowing Socket.Handle,
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> (
        count: Cardinal, peer: POSIX.Kernel.Socket.Address.Storage, length: POSIX.Kernel.Socket.Address.Length
    ) {
        try await capabilities.receive(handle, &output)
    }

    @inlinable
    public func lease(
        from handle: borrowing Socket.Handle
    ) async throws(Socket.Error) -> POSIX.Kernel.Lease? {
        guard let lease = capabilities.lease else { throw .unsupported }
        return try await lease(handle)
    }
}
