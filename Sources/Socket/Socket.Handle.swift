extension Socket {

    public struct Handle: Sendable {
        private let resource: any AnyObject & Sendable
        let writing = Writing()

        public init(_ resource: some AnyObject & Sendable) {
            self.resource = resource
        }
    }
}

extension Socket.Handle {

    public func resource<Resource: AnyObject & Sendable>(
        as type: Resource.Type = Resource.self
    ) throws(Socket.Failure) -> Resource {
        guard let resource = resource as? Resource else { throw .right(.invalidDescriptor) }
        return resource
    }
}
