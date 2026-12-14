#if Blocking
    import Kernel
    import Socket_Blocking
    import Testing

    extension Socket.TCP.Listener {

        @Suite(.serialized, .timeLimit(.minutes(1)))
        enum Test {}
    }

    #if os(macOS)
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
#endif
