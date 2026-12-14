public import Kernel
public import Ownership
public import Span

extension Socket {

    public struct Writer: ~Copyable, ~Escapable {

        public let handle: Ownership.Borrow<Socket.Handle>

        public let capabilities: Socket.Capabilities

        @_lifetime(copy handle)
        internal init(handle: consuming Ownership.Borrow<Socket.Handle>, capabilities: Socket.Capabilities) {
            self.handle = handle
            self.capabilities = capabilities
        }
    }
}

extension Socket.Writer {

    public borrowing func write(
        from bytes: Span<Byte>
    ) async throws(Socket.Error) -> Cardinal {
        try await capabilities.write(handle.value, bytes)
    }

    public borrowing func shutdown() throws(Socket.Error) {
        do throws(POSIX.Kernel.Socket.Shutdown.Error) {
            try POSIX.Kernel.Socket.Shutdown.shutdown(handle.value.descriptor, how: .write)
        } catch {
            switch error {
            case .platform(let err): throw .platform(err.code)
            }
        }
    }
}
