#if !os(Windows)
    public import Kernel
    import Kernel_Event

    extension Socket {

        public enum Address: Sendable {

            case ipv4(Kernel.Socket.Address.IPv4)

            case ipv6(Kernel.Socket.Address.IPv6)

            case unix(Kernel.Socket.Address.Unix)
        }
    }

    extension Socket.Address {

        public init?(_ storage: Kernel.Socket.Address.Storage) {
            if let address = storage.ipv4 {
                self = .ipv4(address)
            } else if let address = storage.ipv6 {
                self = .ipv6(address)
            } else if let address = storage.unix {
                self = .unix(address)
            } else {
                return nil
            }
        }

        public var family: Kernel.Socket.Address.Family {
            switch self {
            case .ipv4: .inet
            case .ipv6: .inet6
            case .unix: .unix
            }
        }

        public var storage: Kernel.Socket.Address.Storage {
            switch self {
            case .ipv4(let address): address.storage
            case .ipv6(let address): address.storage
            case .unix(let address): address.storage
            }
        }

        public var length: Kernel.Socket.Address.Length {
            switch self {
            case .ipv4: Kernel.Socket.Address.IPv4.size
            case .ipv6: Kernel.Socket.Address.IPv6.size
            case .unix(let address): address.length
            }
        }
    }

    extension Socket {

        static func local(_ descriptor: borrowing Kernel.Descriptor) throws(Failure) -> Address? {
            do throws(Kernel.Socket.Error) {
                return Address(try Kernel.Socket.Name.local(descriptor).address)
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }
    }
#endif
