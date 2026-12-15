#if Blocking && Event
    import Kernel
    import Socket
    import Span
    import IO

    extension Socket.TCP.Connection {

        borrowing func read(into buffer: UnsafeMutableRawBufferPointer) async throws(Socket.Error) -> Int {
            var output = unsafe Span<Byte>.Output(
                buffer: buffer.assumingMemoryBound(to: Byte.self),
                initializedCount: 0
            )
            return try await Int(bitPattern: read(into: &output))
        }

        borrowing func write(from buffer: UnsafeRawBufferPointer) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: write(from: unsafe Span<Byte>(_unsafeBytes: buffer)))
        }

        borrowing func write(from buffer: UnsafeMutableRawBufferPointer) async throws(Socket.Error) -> Int {
            unsafe try await write(from: UnsafeRawBufferPointer(buffer))
        }
    }

    extension Socket.Unix.Connection {

        borrowing func read(into buffer: UnsafeMutableRawBufferPointer) async throws(Socket.Error) -> Int {
            var output = unsafe Span<Byte>.Output(
                buffer: buffer.assumingMemoryBound(to: Byte.self),
                initializedCount: 0
            )
            return try await Int(bitPattern: read(into: &output))
        }

        borrowing func write(from buffer: UnsafeRawBufferPointer) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: write(from: unsafe Span<Byte>(_unsafeBytes: buffer)))
        }
    }

    extension Socket.UDP.Endpoint {

        borrowing func send(
            _ buffer: UnsafeRawBufferPointer,
            to peer: Kernel.Socket.Address.Storage,
            length: Kernel.Socket.Address.Length
        ) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: peer, length: length))
        }

        borrowing func send(
            _ buffer: UnsafeRawBufferPointer,
            to address: Kernel.Socket.Address.IPv4
        ) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
        }

        borrowing func send(
            _ buffer: UnsafeRawBufferPointer,
            to address: Kernel.Socket.Address.IPv6
        ) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
        }

        borrowing func receive(
            into buffer: UnsafeMutableRawBufferPointer
        ) async throws(Socket.Error) -> (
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

    extension IO where Capabilities == Socket.Capabilities {

        func read(
            from handle: borrowing Socket.Handle,
            into buffer: UnsafeMutableRawBufferPointer
        ) async throws(Socket.Error) -> Int {
            var output = unsafe Span<Byte>.Output(
                buffer: buffer.assumingMemoryBound(to: Byte.self),
                initializedCount: 0
            )
            return try await Int(bitPattern: read(from: handle, into: &output))
        }

        func write(
            to handle: borrowing Socket.Handle,
            from buffer: UnsafeRawBufferPointer
        ) async throws(Socket.Error) -> Int {
            try await Int(bitPattern: write(to: handle, from: unsafe Span<Byte>(_unsafeBytes: buffer)))
        }
    }
#endif
