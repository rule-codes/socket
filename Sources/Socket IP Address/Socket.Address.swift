#if IPAddress && !os(Windows)
    public import IP_Address
    import IP_Address_ISO_9945
    import Kernel
    public import Socket

    extension Socket.Address {

        public init(
            _ address: IP.Address,
            // swift-linter:disable:next raw concept
            // REASON: the port as the kernel's socket addresses take it, 16 bits, where 0 asks for any free port; the same raw type Kernel.Socket.Address uses.
            port: UInt16 = 0
        ) {
            switch address {
            case .v4(let address): self = .ipv4(Kernel.Socket.Address.IPv4(address, port: port))
            case .v6(let address): self = .ipv6(Kernel.Socket.Address.IPv6(address, port: port))
            }
        }
    }
#endif
