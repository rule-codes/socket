#if !os(Windows)
    public import Byte
    public import Cardinal
    public import Kernel
    public import Kernel_Event
    public import Thread_Lease

    extension Socket {

        // UNFROZEN: a back end that lends its own buffers adds operations of its own
        public struct Capabilities: Sendable {

            public let open: @Sendable (consuming Kernel.Descriptor, Kernel.Event.Interest) async throws(Failure) -> Handle

            public let connect: @Sendable (Handle, Address) async throws(Failure) -> Void

            public let accept: @Sendable (Handle) async throws(Failure) -> ISO.`9945`.Kernel.Socket.Accept.Result

            public let read: @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Cardinal

            public let write: @Sendable (Handle, Span<Byte>) async throws(Failure) -> Cardinal

            public let receive: @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Datagram

            public let send: @Sendable (Handle, Span<Byte>, Address) async throws(Failure) -> Cardinal

            public let address: @Sendable (Handle) throws(Failure) -> Address?

            public let peer: @Sendable (Handle) throws(Failure) -> Address?

            public let end: @Sendable (Handle, Kernel.Socket.Shutdown.How) -> Void

            public let close: @Sendable (consuming Handle) async -> Void

            public let lease: (@Sendable (Handle) async throws(Failure) -> sending Kernel.Lease?)?

            public let lend: (@Sendable (Handle, inout Kernel.Lease) async throws(Failure) -> Cardinal)?

            public init(
                open: @escaping @Sendable (consuming Kernel.Descriptor, Kernel.Event.Interest) async throws(Failure) -> Handle,
                connect: @escaping @Sendable (Handle, Address) async throws(Failure) -> Void,
                accept: @escaping @Sendable (Handle) async throws(Failure) -> ISO.`9945`.Kernel.Socket.Accept.Result,
                read: @escaping @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Cardinal,
                write: @escaping @Sendable (Handle, Span<Byte>) async throws(Failure) -> Cardinal,
                receive: @escaping @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Datagram,
                send: @escaping @Sendable (Handle, Span<Byte>, Address) async throws(Failure) -> Cardinal,
                address: @escaping @Sendable (Handle) throws(Failure) -> Address?,
                peer: @escaping @Sendable (Handle) throws(Failure) -> Address?,
                end: @escaping @Sendable (Handle, Kernel.Socket.Shutdown.How) -> Void,
                close: @escaping @Sendable (consuming Handle) async -> Void,
                lease: (@Sendable (Handle) async throws(Failure) -> sending Kernel.Lease?)? = nil,
                lend: (@Sendable (Handle, inout Kernel.Lease) async throws(Failure) -> Cardinal)? = nil
            ) {
                self.open = open
                self.connect = connect
                self.accept = accept
                self.read = read
                self.write = write
                self.receive = receive
                self.send = send
                self.address = address
                self.peer = peer
                self.end = end
                self.close = close
                self.lease = lease
                self.lend = lend
            }
        }
    }
#endif
