public import IO
public import Kernel

extension Socket.Unix {

    public actor Listener {

        internal let _handle: Socket.Handle

        internal let _io: IO<Socket.Capabilities>

        internal init(handle: consuming Socket.Handle, io: IO<Socket.Capabilities>) {
            self._handle = handle
            self._io = io
        }
    }
}

extension Socket.Unix.Listener {

    nonisolated public var unownedExecutor: UnownedSerialExecutor {
        unsafe _io.unownedExecutor
    }
}

extension Socket.Unix.Listener {

    public static func bound(
        to address: Kernel.Socket.Address.Unix,
        io: IO<Socket.Capabilities>,
        backlog: Kernel.Socket.Backlog = .max
    ) async throws(Socket.Error) -> Socket.Unix.Listener {
        let socket = try createBindListen(address: address, backlog: backlog)
        try Socket.Event.prepare(socket)
        return Socket.Unix.Listener(handle: try await io.open(consume socket), io: io)
    }

    private static func createBindListen(
        address: Kernel.Socket.Address.Unix,
        backlog: Kernel.Socket.Backlog
    ) throws(Socket.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .unix, kind: .stream)
            try Kernel.Socket.Bind.bind(socket, address: address)
            try Kernel.Socket.Listen.listen(socket, backlog: backlog)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }
}

extension Socket.Unix.Listener {

    public func accept() async throws(Socket.Error) -> Socket.Unix.Connection {
        try await accept(io: _io)
    }

    public func accept(
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> Socket.Unix.Connection {
        let accepted = try await _io.accept(on: _handle)
        let peer = accepted.peer
        return Socket.Unix.Connection(
            handle: try await io.open(consume accepted.descriptor),
            peer: peer,
            io: io
        )
    }
}
