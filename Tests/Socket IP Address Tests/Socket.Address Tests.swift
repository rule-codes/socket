#if IPAddress && !os(Windows)
    import IETF_RFC_3986
    import IP_Address
    import Kernel
    import Socket
    import Socket_IP_Address
    import Testing

    @Suite struct `Socket.Address Tests` {

        @Test
        func `an IPv4 address and its port give the kernel's loopback, and come back`() {
            let address = Socket.Address(.v4(.loopback), port: 8080)
            guard case .ipv4(let socket) = address else {
                Issue.record("not IPv4")
                return
            }
            #expect(socket.address == Kernel.Socket.Address.IPv4.loopback(port: 8080).address)
            #expect(socket.port == 8080)
            #expect(IP.Address(address) == .v4(.loopback))
        }

        @Test
        func `an IPv6 address and its port come back`() {
            let address = Socket.Address(.v6(.loopback), port: 8443)
            guard case .ipv6(let socket) = address else {
                Issue.record("not IPv6")
                return
            }
            #expect(socket.port == 8443)
            #expect(IP.Address(address) == .v6(.loopback))
        }
    }
#endif
