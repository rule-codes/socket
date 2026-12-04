import Thread_Executor
import IO_Kernel
import Kernel
import Sockets
import Testing

extension Sockets.TCP.Listener {

    @Suite(.serialized)
    enum Test {}
}

extension Sockets.TCP.Listener.Test {

    enum Strategy: Sendable, CaseIterable {
        case blocking
        case reactive
    }
}

extension Sockets.TCP.Listener.Test.Strategy {

    func makeIO() -> IO<Sockets.Capabilities> {
        switch self {
        case .blocking: return .blocking(on: Kernel.Thread.Executor(mode: .serial))
        case .reactive: return makeReactiveIO()
        }
    }

    static func makeServer(
        _ strategy: Self
    ) async throws(Sockets.Error) -> (IO<Sockets.Capabilities>, Sockets.TCP.Listener) {
        let io = strategy.makeIO()
        let listener: Sockets.TCP.Listener
        switch strategy {
        case .blocking:
            listener = try Sockets.TCP.Listener.blocking(
                address: Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )

        case .reactive:
            listener = try Sockets.TCP.Listener.reactive(
                address: Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
        }
        return (io, listener)
    }
}

extension Sockets.TCP.Listener.Test {

    static func client(port: UInt16) throws(Sockets.Error) -> Kernel.Descriptor {
        do throws(Kernel.Socket.Error) {
            let socket = try Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            try POSIX.Kernel.Socket.Connect.connect(
                socket,
                address: Kernel.Socket.Address.IPv4.loopback(port: port)
            )
            return socket
        } catch {
            throw .platform(error.code)
        }
    }
}
