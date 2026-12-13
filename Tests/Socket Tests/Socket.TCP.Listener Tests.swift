#if Blocking && Event
    import IO
    import Kernel
    import Socket_Blocking
    import Socket_Event
    import Testing
    import Thread
    import Thread_Event

    extension Socket.TCP.Listener {

        @Suite(.serialized)
        enum Test {}
    }

    extension Socket.TCP.Listener.Test {

        enum Strategy: Sendable, CaseIterable {
            case blocking
            case events
        }
    }

    extension Socket.TCP.Listener.Test.Strategy {

        func makeIO() -> IO<Socket.Capabilities> {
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
        ) async throws(Socket.Error) -> (IO<Socket.Capabilities>, Socket.TCP.Listener) {
            let io = strategy.makeIO()
            let listener = try Socket.TCP.Listener.bound(
                to: Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            return (io, listener)
        }
    }

    extension Socket.TCP.Listener.Test {

        static func client(port: UInt16) throws(Socket.Error) -> Kernel.Descriptor {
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
#endif
