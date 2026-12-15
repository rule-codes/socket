public import Kernel

extension Socket {

    public struct Accepted: ~Copyable, Sendable {

        public var descriptor: Kernel.Descriptor

        public var peer: Kernel.Socket.Address.Storage

        public init(
            descriptor: consuming Kernel.Descriptor,
            peer: Kernel.Socket.Address.Storage
        ) {
            self.descriptor = descriptor
            self.peer = peer
        }
    }
}

extension Socket.Accepted {

    package init(_ result: consuming ISO.`9945`.Kernel.Socket.Accept.Result) {
        let peer = result.address
        self.init(descriptor: result.descriptor, peer: peer)
    }
}
