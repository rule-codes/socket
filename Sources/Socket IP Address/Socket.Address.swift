#if IPAddress && !os(Windows)
    public import IETF_RFC_3986
    public import IP_Address
    import IP_Address_ISO_9945
    import Kernel
    public import Socket

    extension Socket.Address {

        public init(
            _ address: IP.Address,
            port: IETF.RFC.`3986`.URI.Port = 0
        ) {
            switch address {
            case .v4(let address): self = .ipv4(Kernel.Socket.Address.IPv4(address, port: port.rawValue))
            case .v6(let address): self = .ipv6(Kernel.Socket.Address.IPv6(address, port: port.rawValue))
            }
        }
    }
#endif
