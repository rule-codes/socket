#if !os(Windows)
    extension Socket {

        public struct Unreachable: Swift.Error {

            public let attempts: [Attempt]
        }
    }
#endif
