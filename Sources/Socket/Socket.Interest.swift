#if os(Windows)
    extension Socket {

        public struct Interest: OptionSet, Sendable {
            public let rawValue: UInt8

            public init(rawValue: UInt8) {
                self.rawValue = rawValue
            }
        }
    }

    extension Socket.Interest {

        public static let read = Self(rawValue: 1)

        public static let write = Self(rawValue: 2)
    }
#else
    public import Kernel
    public import Kernel_Event

    extension Socket {

        public typealias Interest = Kernel.Event.Interest
    }
#endif
