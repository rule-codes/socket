#if IPAddress && !os(Windows)
    public import IP_Address
    import IP_Address_ISO_9945
    import Kernel
    public import Socket

    extension Socket.Address {

        public init(
            _ address: IP.Address,
            port: IETF.RFC.`768`.Port = 0
        ) {
            let port = IETF.RFC.`768`.Port(port.value)
            switch address {
            case .v4(let address): self = .ipv4(Kernel.Socket.Address.IPv4(address: address, port: port))
            case .v6(let address): self = .ipv6(Kernel.Socket.Address.IPv6(address, port: port))
            }
        }
    }
#endif
