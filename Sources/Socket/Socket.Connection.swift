public import IO
import Kernel
import Kernel_Event
public import Stream

extension Socket {

    public typealias Connection = Stream.Duplex<Reader, Writer>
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
}

extension Socket {

    package static func open(
        _ family: Family,
        _ kind: Kernel.Socket.Kind
    ) throws(Failure) -> Kernel.Socket.Descriptor {
        do throws(Kernel.Socket.Error) {
            #if os(Windows)
                try started.get()
                let descriptor = try Microsoft.Windows32.Kernel.Socket.create(family: family, type: kind)
            #else
                let descriptor = try Kernel.Socket.Create.create(domain: family, kind: kind)
            #endif
            try prepare(descriptor, kind == .stream ? family : nil)
            return descriptor
        } catch {
            throw .right(Error(error))
        }
    }

    static func bind(
        _ descriptor: borrowing Kernel.Socket.Descriptor,
        to address: Address
    ) throws(Kernel.Socket.Error) {
        #if os(Windows)
            try Kernel.Socket.bind(descriptor, address: address.storage)
        #else
            try Kernel.Socket.Bind.bind(descriptor, address: address.storage, length: address.length)
        #endif
    }

    static func prepare(
        _ descriptor: borrowing Kernel.Socket.Descriptor,
        _ family: Family?
    ) throws(Kernel.Socket.Error) {
        #if canImport(Darwin)
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .noSIGPIPE, to: .enabled)
        #endif
        guard family == .inet || family == .inet6 else { return }
        #if os(Windows)
            try Microsoft.Windows32.Kernel.Socket.setNoDelay(descriptor, .enabled)
            try Microsoft.Windows32.Kernel.Socket.setKeepAlive(descriptor, .enabled)
        #else
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .tcp, name: .tcpNoDelay, to: .enabled)
            try ISO.`9945`.Kernel.Socket.Option.set(descriptor, level: .socket, name: .keepAlive, to: .enabled)
        #endif
    }

    #if os(Windows)
        // SOURCE: Microsoft Win32 API, winsock2.h, WSAStartup: once before the first socket of a process.
        private static let started: Result<Void, Kernel.Socket.Error> = {
            do throws(Kernel.Socket.Error) {
                return .success(try Microsoft.Windows32.Kernel.Socket.startup())
            } catch {
                return .failure(error)
            }
        }()
    #endif
}
