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

            static func client(port: UInt16) throws(Socket.Error) -> Kernel.Descriptor {
                do throws(Kernel.Socket.Error) {
                    let socket = try Kernel.Socket.Create.create(domain: .inet, kind: .stream)
                    try Kernel.Socket.Connect.connect(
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
#endif
