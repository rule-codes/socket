public import Kernel

extension Socket {

    public enum Address: Sendable {

        case ipv4(Kernel.Socket.Address.IPv4)

        case ipv6(Kernel.Socket.Address.IPv6)

        #if !os(Windows)
            case unix(Kernel.Socket.Address.Unix)
        #endif
    }

    #if os(Windows)
        public typealias Family = Kernel.Socket.Family
    #else
        public typealias Family = Kernel.Socket.Address.Family
    #endif
}

extension Socket.Address {

    public init?(_ storage: Kernel.Socket.Address.Storage) {
        if let address = storage.ipv4 {
            self = .ipv4(address)
        } else if let address = storage.ipv6 {
            self = .ipv6(address)
        } else {
            #if !os(Windows)
                if let address = storage.unix {
                    self = .unix(address)
                    return
                }
            #endif
            return nil
        }
    }

    public var family: Socket.Family {
        switch self {
        case .ipv4: .inet
        case .ipv6: .inet6

        #if !os(Windows)
            case .unix: .unix
        #endif
        }
    }

    public var storage: Kernel.Socket.Address.Storage {
        switch self {
        case .ipv4(let address): address.storage
        case .ipv6(let address): address.storage

        #if !os(Windows)
            case .unix(let address): address.storage
        #endif
        }
    }

    #if !os(Windows)
        public var length: Kernel.Socket.Address.Length {
            switch self {
            case .ipv4: Kernel.Socket.Address.IPv4.size
            case .ipv6: Kernel.Socket.Address.IPv6.size
            case .unix(let address): address.length
            }
        }
    #endif
}
