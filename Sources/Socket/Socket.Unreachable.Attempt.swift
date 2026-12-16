#if !os(Windows)
    extension Socket.Unreachable {

        public struct Attempt: Sendable {

            public let address: Socket.Address

            public let failure: Socket.Failure
        }
    }
#endif
