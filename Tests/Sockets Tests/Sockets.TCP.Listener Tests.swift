import IO_Kernel
import Kernel
import Sockets
import Testing
import Thread

extension Sockets.TCP.Listener {

    @Suite(.serialized)
    enum Test {}
}

extension Sockets.TCP.Listener.Test {

    enum Strategy: Sendable, CaseIterable {
        case blocking
        case events
    }
}

extension Sockets.TCP.Listener.Test.Strategy {

    func makeIO() -> IO<Sockets.Capabilities> {
        switch self {
        case .blocking: return .blocking(on: Thread.Executor(mode: .serial))
        case .events: return .events(on: Self.loop)
        }
    }

    private static let loop: Kernel.Event.Actor = {
        do throws(Kernel.Event.Failure) {
            return try Kernel.Event.Actor()
        } catch {
            fatalError("The event actor for the listener tests is unavailable: \(error)")
        }
    }()

    static func makeServer(
        _ strategy: Self
    ) async throws(Sockets.Error) -> (IO<Sockets.Capabilities>, Sockets.TCP.Listener) {
        let io = strategy.makeIO()
        let listener = try Sockets.TCP.Listener.bound(
            to: Kernel.Socket.Address.IPv4.loopback(port: 0),
            io: io
        )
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
