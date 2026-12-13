public import Kernel
public import Thread_Event

extension Socket.TCP {

    public actor Listener {

        internal let _fd: Kernel.Descriptor

        internal let _io: IO<Socket.Capabilities>

        internal init(fd: consuming Kernel.Descriptor, io: IO<Socket.Capabilities>) {
            self._fd = fd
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
        to address: Kernel.Socket.Address.IPv4,
        io: IO<Socket.Capabilities>,
        backlog: Kernel.Socket.Backlog = .max
    ) throws(Socket.Error) -> Socket.TCP.Listener {
        let fd = try createBindListen(address: address, backlog: backlog)
        try Socket.Event.prepare(fd)
        return Socket.TCP.Listener(fd: consume fd, io: io)
    }

    public static func bound(
        to address: Kernel.Socket.Address.IPv6,
        io: IO<Socket.Capabilities>,
        backlog: Kernel.Socket.Backlog = .max
    ) throws(Socket.Error) -> Socket.TCP.Listener {
        let fd = try createBindListen(address: address, backlog: backlog)
        try Socket.Event.prepare(fd)
        return Socket.TCP.Listener(fd: consume fd, io: io)
    }

    private static func createBindListen(
        address: Kernel.Socket.Address.IPv4,
        backlog: Kernel.Socket.Backlog
    ) throws(Socket.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            try Kernel.Socket.Bind.bind(socket, address: address)
            try Kernel.Socket.Listen.listen(socket, backlog: backlog)
            return socket
        } catch {
            throw .platform(error.code)
        }
    }

    private static func createBindListen(
        address: Kernel.Socket.Address.IPv6,
        backlog: Kernel.Socket.Backlog
    ) throws(Socket.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .inet6, kind: .stream)
            try Kernel.Socket.Bind.bind(socket, address: address)
            try Kernel.Socket.Listen.listen(socket, backlog: backlog)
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
        let result = try await _io.accept(on: _fd)
        let peer = result.address
        return Socket.TCP.Connection(
            descriptor: consume result.descriptor,
            peer: peer,
            io: io
        )
    }
}

extension Socket.TCP.Listener {

    public func port() throws(Socket.Error) -> UInt16 {
        let storage: Kernel.Socket.Address.Storage
        do throws(Kernel.Socket.Error) {
            storage = try Kernel.Socket.Name.local(_fd).address
        } catch {
            throw .platform(error.code)
        }
        return storage._port
    }
}
