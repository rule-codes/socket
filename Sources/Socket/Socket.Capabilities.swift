public import Kernel
public import Span

extension Socket {

    public struct Capabilities: Sendable {

        public let read:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor,
                inout Span<Byte>.Output
            ) async throws(Socket.Error) -> Cardinal

        public let write:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor,
                Span<Byte>
            ) async throws(Socket.Error) -> Cardinal

        public let close: @Sendable (consuming POSIX.Kernel.Descriptor) async -> Void

        public let accept:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor
            ) async throws(Socket.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result

        public let connect:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor,
                POSIX.Kernel.Socket.Address.Storage,
                POSIX.Kernel.Socket.Address.Length
            ) async throws(Socket.Error) -> Void

        public let send:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor,
                Span<Byte>,
                POSIX.Kernel.Socket.Address.Storage,
                POSIX.Kernel.Socket.Address.Length
            ) async throws(Socket.Error) -> Cardinal

        public let receive:
            @Sendable (
                borrowing POSIX.Kernel.Descriptor,
                inout Span<Byte>.Output
            ) async throws(Socket.Error) -> (
                count: Cardinal,
                peer: POSIX.Kernel.Socket.Address.Storage,
                length: POSIX.Kernel.Socket.Address.Length
            )

        public init(
            read:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor,
                    inout Span<Byte>.Output
                ) async throws(Socket.Error) -> Cardinal,
            write:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor,
                    Span<Byte>
                ) async throws(Socket.Error) -> Cardinal,
            close: @Sendable @escaping (consuming POSIX.Kernel.Descriptor) async -> Void,
            accept:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor
                ) async throws(Socket.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result,
            connect:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor,
                    POSIX.Kernel.Socket.Address.Storage,
                    POSIX.Kernel.Socket.Address.Length
                ) async throws(Socket.Error) -> Void,
            send:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor,
                    Span<Byte>,
                    POSIX.Kernel.Socket.Address.Storage,
                    POSIX.Kernel.Socket.Address.Length
                ) async throws(Socket.Error) -> Cardinal,
            receive:
                @Sendable @escaping (
                    borrowing POSIX.Kernel.Descriptor,
                    inout Span<Byte>.Output
                ) async throws(Socket.Error) -> (
                    count: Cardinal,
                    peer: POSIX.Kernel.Socket.Address.Storage,
                    length: POSIX.Kernel.Socket.Address.Length
                )
        ) {
            self.read = read
            self.write = write
            self.close = close
            self.accept = accept
            self.connect = connect
            self.send = send
            self.receive = receive
        }
    }
}
