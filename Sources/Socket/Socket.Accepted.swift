public import Kernel

extension Socket {

    public struct Accepted: ~Copyable, Sendable {

        public var descriptor: POSIX.Kernel.Descriptor

        public var peer: POSIX.Kernel.Socket.Address.Storage

        public init(
            descriptor: consuming POSIX.Kernel.Descriptor,
            peer: POSIX.Kernel.Socket.Address.Storage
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
