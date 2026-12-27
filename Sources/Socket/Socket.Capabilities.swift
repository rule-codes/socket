public import Byte
public import Cardinal
public import Kernel
import Product_Macro
public import Thread_Lease

extension Socket {

    // UNFROZEN: a back end that lends its own buffers adds operations of its own
    @Memberwise
    public struct Capabilities: Sendable {

        public let open: @Sendable (consuming Kernel.Socket.Descriptor, Interest) async throws(Failure) -> Handle

        public let connect: @Sendable (Handle, Address) async throws(Failure) -> Void

        public let accept: @Sendable (Handle) async throws(Failure) -> Accept.Result

        public let read: @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Cardinal

        public let write: @Sendable (Handle, Span<Byte>) async throws(Failure) -> Cardinal

        public let receive: @Sendable (Handle, inout OutputSpan<Byte>) async throws(Failure) -> Datagram

        public let send: @Sendable (Handle, Span<Byte>, Address) async throws(Failure) -> Cardinal

        public let address: @Sendable (Handle) throws(Failure) -> Address?

        public let peer: @Sendable (Handle) throws(Failure) -> Address?

        public let end: @Sendable (Handle, Kernel.Socket.Shutdown.How) -> Void

        public let reset: @Sendable (Handle) -> Void

        public let close: @Sendable (consuming Handle) async -> Void

        @Default(nil) public let lease: (@Sendable (Handle) async throws(Failure) -> sending Kernel.Lease?)?

        @Default(nil) public let lend: (@Sendable (Handle, inout Kernel.Lease) async throws(Failure) -> Cardinal)?
    }
}
