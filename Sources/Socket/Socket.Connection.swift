#if !os(Windows)
    public import IO
    import Kernel
    import Kernel_Event
    public import Stream

    extension Socket {

        public typealias Connection = Stream.Duplex<Reader, Writer>
    }

    extension Stream.Duplex where Reader == Socket.Reader, Writer == Socket.Writer {

        init(_ handle: Socket.Handle, io: IO<Socket.Capabilities>) {
            self.init(reader: Socket.Reader(handle, io: io), writer: Socket.Writer(handle, io: io))
        }
    }

    extension Socket {

        public static func connect(
            to address: Address,
            io: IO<Capabilities>
        ) async throws(Failure) -> Connection {
            let handle = try await io.capabilities.open(open(address.family, .stream), [.read, .write])
            try await io.capabilities.connect(handle, address)
            return Connection(handle, io: io)
        }

        static func open(
            _ family: Kernel.Socket.Address.Family,
            _ kind: Kernel.Socket.Kind
        ) throws(Failure) -> Kernel.Descriptor {
            do throws(Kernel.Socket.Error) {
                let descriptor = try Kernel.Socket.Create.create(domain: family, kind: kind)
                try prepare(descriptor, kind == .stream ? family : nil)
                return descriptor
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        static func prepare(
            _ descriptor: borrowing Kernel.Descriptor,
            _ family: Kernel.Socket.Address.Family?
        ) throws(Kernel.Socket.Error) {
            #if canImport(Darwin)
                try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .noSIGPIPE, to: .enabled)
            #endif
            guard family == .inet || family == .inet6 else { return }
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .tcp, name: .tcpNoDelay, to: .enabled)
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .keepAlive, to: .enabled)
        }
    }
#endif
