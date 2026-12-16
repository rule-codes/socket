#if Blocking && !os(Windows)
    import Kernel
    package import Kernel_Event
    package import Socket

    extension Socket {

        package final class Blocking: Sendable {
            package let descriptor: Kernel.Descriptor
            let waiters: Waiters
            let timeout: Duration?

            init(_ descriptor: consuming Kernel.Descriptor, waiters: Waiters, timeout: Duration?) throws(Failure) {
                guard waiters.isOpen else { throw .left(.shutdown) }
                do throws(Kernel.File.Control.Error) {
                    try Kernel.File.Control.set(descriptor, blocking: .disabled)
                } catch {
                    switch error {
                    case .handle: throw .right(.invalidDescriptor)
                    case .platform(let error): throw .right(.platform(error.code))
                    }
                }
                self.descriptor = descriptor
                self.waiters = waiters
                self.timeout = timeout
            }
        }
    }

    extension Socket.Blocking: Socket.Waiting {

        package func perform<Value: ~Copyable>(
            for interest: Kernel.Event.Interest,
            _ attempt: (borrowing Kernel.Descriptor) throws(Socket.Failure) -> Value?
        ) async throws(Socket.Failure) -> Value {
            let deadline = timeout.map { Clock.Continuous.Deadline.after($0, from: Clock.Continuous.now) }
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard waiters.isOpen else { throw .left(.shutdown) }
                if let value = try attempt(descriptor) { return value }
                try await waiters.wait(for: interest, on: self, until: deadline)
            }
        }
    }
#endif
