#if Completion && os(Linux)
    import Kernel
    import Kernel_Event
    import Socket
    import Thread_Completion
    import Thread_Lease

    extension Socket {

        // swift-linter:disable:next unchecked sendable without reason
        // REASON: the actor's thread alone touches `accepting` while a listener is open, and `receiving`, `rest` and `offset` while a reader is; the close, the end or the deinit that takes them comes after the last call that used them.
        final class Completion: @unchecked Sendable {
            let descriptor: Kernel.Descriptor
            let actor: Kernel.Completion.Actor
            var accepting: Kernel.Completion.Actor.Series?
            var receiving: Kernel.Completion.Actor.Series?
            var rest: Kernel.Lease?
            var offset = 0

            init(_ descriptor: consuming Kernel.Descriptor, actor: Kernel.Completion.Actor) throws(Failure) {
                guard !actor.isShutdown else { throw .left(.shutdown) }
                try Attempt.prepare(descriptor)
                self.descriptor = descriptor
                self.actor = actor
            }

            deinit {
                if let accepting { actor.release(accepting) }
                if let receiving { actor.release(receiving) }
            }
        }
    }

    extension Socket.Completion: Socket.Waiting {

        func perform<Value: ~Copyable>(
            for interest: Kernel.Event.Interest,
            _ attempt: (borrowing Kernel.Descriptor) throws(Socket.Failure) -> Value?
        ) async throws(Socket.Failure) -> Value {
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard !actor.isShutdown else { throw .left(.shutdown) }
                if let value = try attempt(descriptor) { return value }
                try await actor.wait(for: interest, on: self)
            }
        }

        func end(_ how: Kernel.Socket.Shutdown.How) {
            if how == .read {
                if let series = receiving.take() { actor.release(series) }
                rest = nil
            }
            Socket.Attempt.end(descriptor, how)
        }

        static func close(_ socket: consuming Socket.Completion) async {
            let (actor, series) = (socket.actor, socket.accepting)
            _ = consume socket
            if let series { await actor.abandon(series) }
        }
    }
#endif
