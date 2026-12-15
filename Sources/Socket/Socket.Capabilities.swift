public import Kernel
public import Span
public import Thread_Event

extension Socket {

    public struct Capabilities: Sendable {

        public let read:
            @Sendable (
                borrowing Socket.Handle,
                inout Span<Byte>.Output
            ) async throws(Socket.Error) -> Cardinal

        public let write:
            @Sendable (
                borrowing Socket.Handle,
                Span<Byte>
            ) async throws(Socket.Error) -> Cardinal

        public let open:
            @Sendable (
                consuming POSIX.Kernel.Descriptor
            ) async throws(Socket.Error) -> Socket.Handle

        public let close: @Sendable (consuming Socket.Handle) async -> Void

        public let accept:
            @Sendable (
                borrowing Socket.Handle
            ) async throws(Socket.Error) -> Socket.Accepted

        public let connect:
            @Sendable (
                borrowing Socket.Handle,
                POSIX.Kernel.Socket.Address.Storage,
                POSIX.Kernel.Socket.Address.Length
            ) async throws(Socket.Error) -> Void

        public let send:
            @Sendable (
                borrowing Socket.Handle,
                Span<Byte>,
                POSIX.Kernel.Socket.Address.Storage,
                POSIX.Kernel.Socket.Address.Length
            ) async throws(Socket.Error) -> Cardinal

        public let receive:
            @Sendable (
                borrowing Socket.Handle,
                inout Span<Byte>.Output
            ) async throws(Socket.Error) -> (
                count: Cardinal,
                peer: POSIX.Kernel.Socket.Address.Storage,
                length: POSIX.Kernel.Socket.Address.Length
            )

        public let lease:
            (
                @Sendable (
                    borrowing Socket.Handle
                ) async throws(Socket.Error) -> POSIX.Kernel.Lease?
            )?

        public let lend:
            (
                @Sendable (
                    borrowing Socket.Handle,
                    inout POSIX.Kernel.Lease
                ) async throws(Socket.Error) -> Cardinal
            )?

        public let writing: (@Sendable () async -> Socket.Capabilities)?

        public init(
            open:
                @Sendable @escaping (
                    consuming POSIX.Kernel.Descriptor
                ) async throws(Socket.Error) -> Socket.Handle,
            read:
                @Sendable @escaping (
                    borrowing Socket.Handle,
                    inout Span<Byte>.Output
                ) async throws(Socket.Error) -> Cardinal,
            write:
                @Sendable @escaping (
                    borrowing Socket.Handle,
                    Span<Byte>
                ) async throws(Socket.Error) -> Cardinal,
            close: @Sendable @escaping (consuming Socket.Handle) async -> Void,
            accept:
                @Sendable @escaping (
                    borrowing Socket.Handle
                ) async throws(Socket.Error) -> Socket.Accepted,
            connect:
                @Sendable @escaping (
                    borrowing Socket.Handle,
                    POSIX.Kernel.Socket.Address.Storage,
                    POSIX.Kernel.Socket.Address.Length
                ) async throws(Socket.Error) -> Void,
            send:
                @Sendable @escaping (
                    borrowing Socket.Handle,
                    Span<Byte>,
                    POSIX.Kernel.Socket.Address.Storage,
                    POSIX.Kernel.Socket.Address.Length
                ) async throws(Socket.Error) -> Cardinal,
            receive:
                @Sendable @escaping (
                    borrowing Socket.Handle,
                    inout Span<Byte>.Output
                ) async throws(Socket.Error) -> (
                    count: Cardinal,
                    peer: POSIX.Kernel.Socket.Address.Storage,
                    length: POSIX.Kernel.Socket.Address.Length
                ),
            lease:
                (
                    @Sendable (
                        borrowing Socket.Handle
                    ) async throws(Socket.Error) -> POSIX.Kernel.Lease?
                )? = nil,
            lend:
                (
                    @Sendable (
                        borrowing Socket.Handle,
                        inout POSIX.Kernel.Lease
                    ) async throws(Socket.Error) -> Cardinal
                )? = nil,
            writing: (@Sendable () async -> Socket.Capabilities)? = nil
        ) {
            self.open = open
            self.read = read
            self.write = write
            self.close = close
            self.accept = accept
            self.connect = connect
            self.send = send
            self.receive = receive
            self.lease = lease
            self.lend = lend
            self.writing = writing
        }
    }
}
