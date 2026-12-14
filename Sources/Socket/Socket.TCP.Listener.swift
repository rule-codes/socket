public import IO
public import Kernel

extension Socket.TCP {

    public actor Listener {

        internal let _handle: Socket.Handle

        internal let _io: IO<Socket.Capabilities>

        internal init(handle: consuming Socket.Handle, io: IO<Socket.Capabilities>) {
            self._handle = handle
            self._io = io
        }
    }
}

extension Socket.TCP.Listener {

    nonisolated public var unownedExecutor: UnownedSerialExecutor {
        unsafe _io.unownedExecutor
    }
}

extension Socket.TCP.Listener {

    public static func bound(
        to address: POSIX.Kernel.Socket.Address.IPv4,
        io: IO<Socket.Capabilities>,
        backlog: POSIX.Kernel.Socket.Backlog = .max
    ) async throws(Socket.Error) -> Socket.TCP.Listener {
        let fd = try createBindListen(address: address, backlog: backlog)
        try Socket.Event.prepare(fd)
        return Socket.TCP.Listener(handle: try await io.open(consume fd), io: io)
    }

    public static func bound(
        to address: POSIX.Kernel.Socket.Address.IPv6,
        io: IO<Socket.Capabilities>,
        backlog: POSIX.Kernel.Socket.Backlog = .max
    ) async throws(Socket.Error) -> Socket.TCP.Listener {
        let fd = try createBindListen(address: address, backlog: backlog)
        try Socket.Event.prepare(fd)
        return Socket.TCP.Listener(handle: try await io.open(consume fd), io: io)
    }

    private static func createBindListen(
        address: POSIX.Kernel.Socket.Address.IPv4,
        backlog: POSIX.Kernel.Socket.Backlog
    ) throws(Socket.Error) -> POSIX.Kernel.Descriptor {
        do throws(POSIX.Kernel.Socket.Error) {
            let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            try POSIX.Kernel.Socket.Bind.bind(socket, address: address)
            try POSIX.Kernel.Socket.Listen.listen(socket, backlog: backlog)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }

    private static func createBindListen(
        address: POSIX.Kernel.Socket.Address.IPv6,
        backlog: POSIX.Kernel.Socket.Backlog
    ) throws(Socket.Error) -> POSIX.Kernel.Descriptor {
        do throws(POSIX.Kernel.Socket.Error) {
            let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet6, kind: .stream)
            try POSIX.Kernel.Socket.Bind.bind(socket, address: address)
            try POSIX.Kernel.Socket.Listen.listen(socket, backlog: backlog)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }
}

extension Socket.TCP.Listener {

    public func accept() async throws(Socket.Error) -> Socket.TCP.Connection {
        try await accept(io: _io)
    }

    public func accept(
        io: IO<Socket.Capabilities>
    ) async throws(Socket.Error) -> Socket.TCP.Connection {
        let accepted = try await _io.accept(on: _handle)
        let peer = accepted.peer
        return Socket.TCP.Connection(
            handle: try await io.open(consume accepted.descriptor),
            peer: peer,
            io: io
        )
    }
}

extension Socket.TCP.Listener {

    nonisolated public var connections: Connections {
        Connections(listener: self)
    }
}

extension Socket.TCP.Listener {

    public func port() throws(Socket.Error) -> UInt16 {
        let storage: POSIX.Kernel.Socket.Address.Storage
        do throws(POSIX.Kernel.Socket.Error) {
            storage = try POSIX.Kernel.Socket.Name.local(_handle.descriptor).address
        } catch {
            throw .platform(error.code)
        }
        return storage._port
    }
}
