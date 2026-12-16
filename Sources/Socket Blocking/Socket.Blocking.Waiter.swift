#if Blocking && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Async_Lifecycle
    import Either
    import Thread

    extension Socket.Blocking {

        actor Waiter {
            nonisolated let wakeup: Kernel.Wakeup.Channel
            nonisolated private let executor = Thread::Thread.Executor(mode: .serial)
            private let kernel: Kernel.Event.Wait

            init() throws(Socket.Failure) {
                do throws(Kernel.Event.Driver.Error) {
                    let kernel = try Kernel.Event.Wait()
                    self.wakeup = kernel.wakeup
                    self.kernel = kernel
                } catch {
                    throw Socket.Failure(error)
                }
            }
        }
    }

    extension Socket.Blocking.Waiter {

        nonisolated var unownedExecutor: UnownedSerialExecutor {
            unsafe executor.asUnownedSerialExecutor()
        }

        func wait(
            for interest: Kernel.Event.Interest,
            on resource: Socket.Blocking,
            until deadline: Clock.Continuous.Deadline?,
            while waiters: Socket.Blocking.Waiters
        ) async throws(Socket.Failure) {
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard waiters.isOpen else { throw .left(.shutdown) }
                let outcome = await withTaskCancellationHandler {
                    poll(for: interest, on: resource.descriptor, until: deadline)
                } onCancel: {
                    wakeup.wake()
                }
                switch outcome {
                case .success(.ready): return
                case .success(.expired): throw .left(.timeout)
                case .success(.woken): continue
                case .failure(let error): throw Socket.Failure(error)
                }
            }
        }

        private func poll(
            for interest: Kernel.Event.Interest,
            on descriptor: borrowing Kernel.Descriptor,
            until deadline: Clock.Continuous.Deadline?
        ) -> Result<Kernel.Event.Wait.Outcome, Kernel.Event.Driver.Error> {
            do throws(Kernel.Event.Driver.Error) {
                return .success(try kernel.wait(for: interest, on: descriptor, until: deadline))
            } catch {
                return .failure(error)
            }
        }
    }

    extension Either where Left == Async.Lifecycle.Error, Right == Kernel.Event.Error {

        fileprivate init(_ error: Kernel.Event.Driver.Error) {
            self =
                switch error {
                case .platform(let code): .right(.platform(code))
                case .invalidDescriptor: .right(.invalidDescriptor)
                case .notRegistered: .right(.notRegistered)
                case .unsupportedPlatform: .right(.platform(.ENOTSUP))
                }
        }
    }
#endif
