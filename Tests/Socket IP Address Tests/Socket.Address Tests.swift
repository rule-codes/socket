#if IPAddress && !os(Windows)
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

        @Test
        func `an IPv6 address keeps its family, its length and its value through the kernel's storage`() throws {
            let address = Socket.Address(.v6(.loopback), port: 8443)
            #expect(address.family == .inet6)
            #expect(address.length == Kernel.Socket.Address.IPv6.size)
            let back = try #require(Socket.Address(address.storage))
            #expect(IP.Address(back) == .v6(.loopback))
        }

        @Test
        func `a Unix path is no IP address`() throws {
            #expect(IP.Address(.unix(try Kernel.Socket.Address.Unix(path: "/tmp/none"))) == nil)
        }
    }
#endif
