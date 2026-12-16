#if IPAddress && !os(Windows)
    public import IP_Address
    import IP_Address_ISO_9945
    public import Socket

    extension IP.Address {

        public init?(_ address: Socket.Address) {
            switch address {
            case .ipv4(let address): self = .v4(IETF.RFC.`791`.IPv4.Address(address))
            case .ipv6(let address): self = .v6(IETF.RFC.`4291`.IPv6.Address(address))
            case .unix: return nil
            }
        }
    }
#endif
