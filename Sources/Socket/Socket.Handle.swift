#if !os(Windows)
    extension Socket {

        public struct Handle: Sendable {
            private let resource: any AnyObject & Sendable

            public init(_ resource: some AnyObject & Sendable) {
                self.resource = resource
            }
        }
    }

    extension Socket.Handle {

        public func resource<Resource: AnyObject & Sendable>(as type: Resource.Type = Resource.self) -> Resource {
            guard let resource = resource as? Resource else {
                preconditionFailure("a Socket.Handle works only with the IO that opened it")
            }
            return resource
        }
    }
#endif
