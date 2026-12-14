public import Kernel
public import Ownership
public import Span
public import Thread_Event

extension Socket {

    public struct Reader: ~Copyable, ~Escapable {

        public let handle: Ownership.Borrow<Socket.Handle>

        public let capabilities: Socket.Capabilities

        @_lifetime(copy handle)
        internal init(handle: consuming Ownership.Borrow<Socket.Handle>, capabilities: Socket.Capabilities) {
            self.handle = handle
            self.capabilities = capabilities
        }
    }
}

extension Socket.Reader {

    public borrowing func read(
        into output: inout Span<Byte>.Output
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.read(handle.value, &output)
    }

    public borrowing func receive() async throws(Socket.Error) -> POSIX.Kernel.Lease? {
        guard let lease = capabilities.lease else { throw .unsupported }
        return try await lease(handle.value)
    }
}
