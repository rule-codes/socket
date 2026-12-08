import IO_Kernel
import Kernel
import Sockets
import Span

extension Sockets.TCP.Connection {

    borrowing func read(into buffer: UnsafeMutableRawBufferPointer) async throws(Sockets.Error) -> Int {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        return try await Int(bitPattern: read(into: &output))
    }

    borrowing func write(from buffer: UnsafeRawBufferPointer) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: write(from: unsafe Span<Byte>(_unsafeBytes: buffer)))
    }

    borrowing func write(from buffer: UnsafeMutableRawBufferPointer) async throws(Sockets.Error) -> Int {
        unsafe try await write(from: UnsafeRawBufferPointer(buffer))
    }
}

extension Sockets.UDP.Endpoint {

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to peer: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: peer, length: length))
    }

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to address: Kernel.Socket.Address.IPv4
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
    }

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to address: Kernel.Socket.Address.IPv6
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
    }

    borrowing func receive(
        into buffer: UnsafeMutableRawBufferPointer
    ) async throws(Sockets.Error) -> (
        count: Int, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        let result = try await receive(into: &output)
        return (count: Int(bitPattern: result.count), peer: result.peer, length: result.length)
    }
}

extension IO where Capabilities == Sockets.Capabilities {

    func read(
        from fd: borrowing Kernel::Kernel.Descriptor,
        into buffer: UnsafeMutableRawBufferPointer
    ) async throws(Sockets.Error) -> Int {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        return try await Int(bitPattern: read(from: fd, into: &output))
    }

    func write(
        to fd: borrowing Kernel::Kernel.Descriptor,
        from buffer: UnsafeRawBufferPointer
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: write(to: fd, from: unsafe Span<Byte>(_unsafeBytes: buffer)))
    }
}
