#if !os(Windows)
    public import Kernel
    public import Kernel_Event
    public import Stream
    public import Thread_Event

    extension Socket {

        public typealias Connection = Stream.Duplex<Reader, Writer>
    }

    extension Stream.Duplex where Reader == Socket.Reader, Writer == Socket.Writer {

        init(_ registration: Kernel.Event.Registration) {
            self.init(reader: Socket.Reader(registration), writer: Socket.Writer(registration))
        }
    }

    extension Socket {

        public static func connect(
            to address: Address,
            on events: Kernel.Event.Actor
        ) async throws(Failure) -> Connection {
            let descriptor = try open(address.family, .stream)
            let registration = try await events.register(descriptor, for: [.read, .write])
            try await connect(registration, to: address)
            return Connection(registration)
        }

        static func connect(_ registration: Kernel.Event.Registration, to address: Address) async throws(Failure) {
            var started = false
            try await registration.perform(for: .write) { descriptor throws(Failure) -> Void? in
                do throws(Kernel.Socket.Error) {
                    if !started {
                        started = true
                        switch try Kernel.Socket.Connect.start(
                            descriptor,
                            address: address.storage,
                            length: address.length
                        ) {
                        case .connected: return ()
                        case .pending: return nil
                        }
                    }
                    try Kernel.Socket.Connect.finish(descriptor)
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
                do throws(Kernel.Socket.Error) {
                    _ = try Kernel.Socket.Name.peer(descriptor)
                    return ()
                } catch  where error.code == .ENOTCONN {
                    return nil
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
            }
        }

        static func open(
            _ family: Kernel.Socket.Address.Family,
            _ kind: Kernel.Socket.Kind
        ) throws(Failure) -> Kernel.Descriptor {
            do throws(Kernel.Socket.Error) {
                let descriptor = try Kernel.Socket.Create.create(domain: family, kind: kind)
                if kind == .stream { try prepare(descriptor, family) }
                return descriptor
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
        }

        static func prepare(
            _ descriptor: borrowing Kernel.Descriptor,
            _ family: Kernel.Socket.Address.Family
        ) throws(Kernel.Socket.Error) {
            guard family == .inet || family == .inet6 else { return }
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .tcp, name: .tcpNoDelay, to: .enabled)
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .keepAlive, to: .enabled)
        }
    }
#endif
