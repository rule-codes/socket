#if Blocking && Event
    import IO
    import Kernel
    import Socket_Blocking
    import Socket_Event
    #if Completion
        import Socket_Completion
    #endif
    #if Completion && os(Linux)
        import Linux_Kernel
    #endif
    import Testing
    import Thread
    import Thread_Event

    extension Socket.TCP.Listener {

        @Suite(.serialized, .timeLimit(.minutes(1)))
        enum Test {}
    }

    extension Socket.TCP.Listener.Test {

        enum Strategy: Sendable {
            case blocking
            case events
            #if Completion && os(Linux)
                case completion
            #endif
        }
    }

    extension Socket.TCP.Listener.Test.Strategy {

        static var available: [Self] {
            #if Completion && os(Linux)
                guard Linux.Kernel.IO.Uring.isSupported else { return [.blocking, .events] }
                return [.blocking, .events, .completion]
            #else
                return [.blocking, .events]
            #endif
        }
    }

    extension Socket.TCP.Listener.Test.Strategy {

        func makeIO() async -> IO<Socket.Capabilities> {
            switch self {
            case .blocking: return .blocking(on: Thread.Executor(mode: .serial), timeout: .seconds(10))

            case .events: return .events(on: Self.loop)

            #if Completion && os(Linux)
                case .completion: return await Self.ring.value
            #endif
            }
        }

        #if Completion && os(Linux)
            private static let ring = Task<IO<Socket.Capabilities>, Never> {
                do throws(Socket.Error) {
                    return try await IO<Socket.Capabilities>.completion()
                } catch {
                    fatalError("The completion backend for the listener tests is unavailable: \(error)")
                }
            }
        #endif

        private static let loop: POSIX.Kernel.Event.Actor = {
            do throws(POSIX.Kernel.Event.Failure) {
                return try POSIX.Kernel.Event.Actor()
            } catch {
                fatalError("The event actor for the listener tests is unavailable: \(error)")
            }
        }()

        static func makeServer(
            _ strategy: Self
        ) async throws(Socket.Error) -> (IO<Socket.Capabilities>, Socket.TCP.Listener) {
            let io = await strategy.makeIO()
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            return (io, listener)
        }
    }

    extension Socket.TCP.Listener.Test {

        static func client(port: UInt16) throws(Socket.Error) -> POSIX.Kernel.Descriptor {
            do throws(POSIX.Kernel.Socket.Error) {
                let socket = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
                try POSIX.Kernel.Socket.Connect.connect(
                    socket,
                    address: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port)
                )
                return socket
            } catch {
                throw .platform(error.code)
            }
        }
    }
#endif
