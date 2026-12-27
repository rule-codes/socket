package import Kernel
import Kernel_Event

extension Socket {

    package protocol Waiting: AnyObject, Sendable {

        var descriptor: Kernel.Socket.Descriptor { get }

        func perform<Value: ~Copyable>(
            for interest: Interest,
            _ attempt: (borrowing Kernel.Socket.Descriptor) throws(Failure) -> Value?
        ) async throws(Failure) -> Value
    }
}

extension Socket.Capabilities {

    package init<Resource: Socket.Waiting>(
        waiting type: Resource.Type,
        open: @escaping @Sendable (consuming Kernel.Socket.Descriptor, Socket.Interest) async throws(Socket.Failure) -> Socket.Handle,
        close: @escaping @Sendable (consuming Socket.Handle) async -> Void
    ) {
        self.init(
            open: open,
            connect: { handle, address throws(Socket.Failure) in
                var started = false
                try await handle.resource(as: type).perform(for: .write) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.connect(descriptor, to: address, started: &started)
                }
            },
            accept: { handle throws(Socket.Failure) in
                try await handle.resource(as: type).perform(for: .read, Socket.Attempt.accept)
            },
            read: { handle, output throws(Socket.Failure) in
                try await handle.resource(as: type).perform(for: .read) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.read(descriptor, into: &output)
                }
            },
            write: { handle, bytes throws(Socket.Failure) in
                try await handle.resource(as: type).perform(for: .write) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.write(descriptor, bytes)
                }
            },
            receive: { handle, output throws(Socket.Failure) in
                try await handle.resource(as: type).perform(for: .read) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.receive(descriptor, into: &output)
                }
            },
            send: { handle, bytes, address throws(Socket.Failure) in
                try await handle.resource(as: type).perform(for: .write) { descriptor throws(Socket.Failure) in
                    try Socket.Attempt.send(descriptor, bytes, to: address)
                }
            },
            address: { handle throws(Socket.Failure) in
                try Socket.Attempt.address(handle.resource(as: type).descriptor)
            },
            peer: { handle throws(Socket.Failure) in
                try Socket.Attempt.peer(handle.resource(as: type).descriptor)
            },
            end: { handle, how in
                do throws(Socket.Failure) {
                    Socket.Attempt.end(try handle.resource(as: type).descriptor, how)
                } catch {}
            },
            reset: { handle in
                do throws(Socket.Failure) {
                    Socket.Attempt.reset(try handle.resource(as: type).descriptor)
                } catch {}
            },
            close: close
        )
    }
}
